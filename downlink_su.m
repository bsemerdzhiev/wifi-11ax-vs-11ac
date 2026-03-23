function downlink_su()
  cfgHE = wlanHESUConfig();

  % set up configuration
  cfgHE.ExtendedRange = false;
  cfgHE.ChannelBandwidth = "CBW80";

  cfgHE.APEPLength = 1000;
  cfgHE.MCS = 3;
  cfgHE.ChannelCoding = "LDPC";
  cfgHE.NumSpaceTimeStreams = 1;

  cfgHE.NumTransmitAntennas = 1;

  chanBW = cfgHE.ChannelBandwidth;
  fs = wlanSampleRate(cfgHE);

  % set up the channel
  tgaxChannel = wlanTGaxChannel();

  tgaxChannel.ChannelBandwidth = 'CBW80';
  tgaxChannel.DelayProfile = 'Model-B';
  tgaxChannel.SampleRate = fs;

  % add the noise
  snr = 0:5:40;

  maxNumErrors = 10;
  maxNumPackets = 100;

  numSNR = numel(snr); % Number of SNR points
  packetErrorRate = zeros(1,numSNR);

  % Get occupied subcarrier indices and OFDM parameters
  ofdmInfo = wlanHEOFDMInfo('HE-Data',cfgHE);

  % Indices to extract fields from the PPDU
  ind = wlanFieldIndices(cfgHE);

  %parfor isnr = 1:numSNR % Use 'parfor' to speed up the simulation
  for isnr = 1:numSNR
    % Set random substream index per iteration to ensure that each
    % iteration uses a repeatable set of random numbers
    stream = RandStream('combRecursive',Seed=99);
    stream.Substream = isnr;
    RandStream.setGlobalStream(stream);

    % Convert the SNR per active subcarrier to system SNR to account for
    % noise energy in nulls
    packetSNR = convertSNR(snr(isnr),"snrsc","snr",...
      FFTLength=ofdmInfo.FFTLength,...
      NumActiveSubcarriers=ofdmInfo.NumTones);

    display(packetSNR);
    % Loop to simulate multiple packets
    numPacketErrors = 0;
    numPkt = 1; % Index of packet transmitted
    while numPacketErrors<=maxNumErrors && numPkt<=maxNumPackets
      % Generate a packet with random PSDU
      psduLength = getPSDULength(cfgHE); % PSDU length in bytes
      txPSDU = randi([0 1],psduLength*8,1);
      tx = wlanWaveformGenerator(txPSDU,cfgHE);

      % Add trailing zeros to allow for channel delay
      txPad = [tx; zeros(50,cfgHE.NumTransmitAntennas)];

      % Pass through a fading indoor TGax channel
      reset(tgaxChannel); % Reset channel for different realization
      rx = tgaxChannel(txPad);

      % Pass the waveform through AWGN channel
      rx = awgn(rx,packetSNR);

      % Packet detect and determine coarse packet offset
      coarsePktOffset = wlanPacketDetect(rx,chanBW);
      if isempty(coarsePktOffset) % If empty no L-STF detected; packet error
        numPacketErrors = numPacketErrors+1;
        numPkt = numPkt+1;
        continue; % Go to next loop iteration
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
        numPacketErrors = numPacketErrors+1;
        numPkt = numPkt+1;
        continue; % Go to next loop iteration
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
      numPacketErrors = numPacketErrors+packetError;
      numPkt = numPkt+1;
    end

    % Calculate packet error rate (PER) at SNR point
    packetErrorRate(isnr) = numPacketErrors/(numPkt-1);
    disp(['MCS ' num2str(cfgHE.MCS) ','...
      ' SNR ' num2str(snr(isnr)) ...
      ' completed after ' num2str(numPkt-1) ' packets,'...
      ' PER:' num2str(packetErrorRate(isnr))]);
  end

  % plot the figure with data
  figure;
  semilogy(snr, packetErrorRate, "-*");
  hold on;
  grid on;
  xlabel("SNR (dB)");
  ylabel("PER");
  dataStr = arrayfun(@(x)sprintf("MCS %d", x), cfgHE.MCS, "UniformOutput", false);
  legend(dataStr);
end
