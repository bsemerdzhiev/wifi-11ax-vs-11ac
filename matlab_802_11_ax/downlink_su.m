% https://nl.mathworks.com/help/wlan/ug/802-11ax-packet-error-rate-simulation-for-single-user-format.html
% guide followed for simulating packet TX/RX
function [stats, tx_time] = downlink_su(link_cfg, user_cfg, tgaxChannel, stats, snr, c_u, should_transmit)

  cfgHE = wlanHESUConfig();

  % set up configuration
  cfgHE.ExtendedRange = false;
  cfgHE.ChannelBandwidth = tgaxChannel.ChannelBandwidth;

  cfgHE.APEPLength = user_cfg.APEPLength;
  cfgHE.MCS = user_cfg.MCS;
  cfgHE.ChannelCoding = user_cfg.ChannelCoding;
  cfgHE.NumSpaceTimeStreams = user_cfg.NumSpaceTimeStreams;

  cfgHE.SpatialMapping = 'Fourier';

  cfgHE.NumTransmitAntennas = link_cfg.NumTransmitAntennas;
  cfgHE.GuardInterval = link_cfg.GuardInterval;

  chanBW = cfgHE.ChannelBandwidth;
  fs = wlanSampleRate(cfgHE);

  % Get occupied subcarrier indices and OFDM parameters
  ofdmInfo = wlanHEOFDMInfo('HE-Data',cfgHE);

  % Indices to extract fields from the PPDU
  ind = wlanFieldIndices(cfgHE);

  % Set random substream index per iteration to ensure that each
  % iteration uses a repeatable set of random numbers
  % stream = RandStream('combRecursive',Seed=99);
  % stream.Substream = isnr;
  % RandStream.setGlobalStream(stream);

  % Convert the SNR per active subcarrier to system SNR to account for
  % noise energy in nulls
  packetSNR = convertSNR(snr,"snrsc","snr",...
    FFTLength=ofdmInfo.FFTLength,...
    NumActiveSubcarriers=ofdmInfo.NumTones);

  % Loop to simulate multiple packets
  % Generate a packet with random PSDU
  psduLength = getPSDULength(cfgHE); % PSDU length in bytes
  txPSDU = randi([0 1],psduLength*8,1);
  tx = wlanWaveformGenerator(txPSDU,cfgHE);

  tx_time = size(tx, 1) / fs;

  if should_transmit == 0 
    stats = stats.update_metrics(c_u, "skip", tx_time, 0);
  end

  % Add trailing zeros to allow for channel delay
  txPad = [tx; zeros(2000,cfgHE.NumTransmitAntennas)];

  % Pass through a fading indoor TGax channel
  rx = tgaxChannel(txPad);

  % Pass the waveform through AWGN channel
  rx = awgn(rx,packetSNR, "measured");

  % Packet detect and determine coarse packet offset
  coarsePktOffset = wlanPacketDetect(rx,chanBW);
  if isempty(coarsePktOffset) % If empty no L-STF detected; packet error
    stats = stats.update_metrics(c_u, "not_detected", tx_time, 0);
    return; % Go to next loop iteration
  end

  % Extract L-STF and perform coarse frequency offset correction
  lstf = rx(coarsePktOffset+(ind.LSTF(1):ind.LSTF(2)),:);
  coarseFreqOff = wlanCoarseCFOEstimate(lstf,chanBW);
  rx = frequencyOffset(rx,fs,-coarseFreqOff);

  % Extract the non-HT fields and determine fine packet offset
  nonhtfields = rx(coarsePktOffset+(ind.LSTF(1):ind.LSIG(2)),:);
  finePktOffset = wlanSymbolTimingEstimate(nonhtfields,chanBW);

  % Determine final packet offset
  pktOffset = coarsePktOffset+finePktOffset;

  % If packet detected outwith the range of expected delays from
  % the channel modeling; packet error
  if pktOffset>50
    stats = stats.update_metrics(c_u, "timing_error", tx_time, 0);
    return; % Go to next loop iteration
  end

  % Extract L-LTF and perform fine frequency offset correction
  rxLLTF = rx(pktOffset+(ind.LLTF(1):ind.LLTF(2)),:);
  fineFreqOff = wlanFineCFOEstimate(rxLLTF,chanBW);
  rx = frequencyOffset(rx,fs,-fineFreqOff);

  % HE-LTF demodulation and channel estimation
  rxHELTF = rx(pktOffset+(ind.HELTF(1):ind.HELTF(2)),:);
  heltfDemod = wlanHEDemodulate(rxHELTF,'HE-LTF',cfgHE);
  [chanEst,pilotEst] = wlanHELTFChannelEstimate(heltfDemod,cfgHE);

  % Data demodulate
  rxData = rx(pktOffset+(ind.HEData(1):ind.HEData(2)),:);
  demodSym = wlanHEDemodulate(rxData,'HE-Data',cfgHE);

  % Pilot phase tracking
  demodSym = wlanHETrackPilotError(demodSym,chanEst,cfgHE,'HE-Data');

  % Estimate noise power in HE fields
  nVarEst = wlanHEDataNoiseEstimate(demodSym(ofdmInfo.PilotIndices,:,:),pilotEst,cfgHE);

  % Extract data subcarriers from demodulated symbols and channel
  % estimate
  demodDataSym = demodSym(ofdmInfo.DataIndices,:,:);
  chanEstData = chanEst(ofdmInfo.DataIndices,:,:);

  % Equalization and STBC combining
  [eqDataSym,csi] = wlanHEEqualize(demodDataSym,chanEstData,nVarEst,cfgHE,'HE-Data');

  % Recover data
  rxPSDU = wlanHEDataBitRecover(eqDataSym,nVarEst,csi,cfgHE,LDPCDecodingMethod='norm-min-sum',EarlyTermination=true);

  % Determine if any bits are in error, i.e. a packet error
  packetError = ~isequal(txPSDU,rxPSDU);

  if packetError
    stats = stats.update_metrics(c_u, "decode_error", tx_time, 0);
  else
    stats = stats.update_metrics(c_u, "none", tx_time, numel(rxPSDU));
  end
end
