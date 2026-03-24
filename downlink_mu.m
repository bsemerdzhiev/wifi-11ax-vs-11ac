% https://nl.mathworks.com/help/wlan/ug/recovery-procedure-for-an-802-11ax-packet.html#HESignalRecoveryExample-13
% extensively followed when writing the code for the simulation
function stats = downlink_mu(link_cfg, user_cfg, numUsers, tgaxChannel, stats, snr)
  cfgMU = wlanHEMUConfig(0);

  numRx = link_cfg.NumReceiveAntennas; % Number of receive antennas
  numTx = link_cfg.NumTransmitAntennas;

  cfgMU.NumTransmitAntennas = numTx;

  % Configure RU 1 and user 1
  for i=1:numel(cfgMU.RU)
    cfgMU.RU{i}.SpatialMapping = 'Fourier';
  end

  for c_u=1:numUsers
    cfgMU.User{c_u}.STAID = c_u;
    cfgMU.User{c_u}.APEPLength = user_cfg(c_u).APEPLength;
    cfgMU.User{c_u}.MCS = user_cfg(c_u).MCS;

    cfgMU.User{c_u}.NumSpaceTimeStreams = user_cfg(c_u).NumSpaceTimeStreams;
    cfgMU.User{c_u}.ChannelCoding = user_cfg(c_u).ChannelCoding;
  end
  
  cfgMU.GuardInterval = link_cfg.GuardInterval;

  guardInterval = link_cfg.GuardInterval; % in us
  chanBW = cfgMU.ChannelBandwidth;

  % disp(chanBW);
  % release(tgaxChannel);

  sr = wlanSampleRate(cfgMU);

  ofdmInfo = cell(1, numel(cfgMU.RU));

  for i=1:numel(cfgMU.RU)
    ofdmInfo{i} = wlanHEOFDMInfo('HE-Data',cfgMU, i);
  end

  % -----------------------------------------------------------------------------

  % sends packets to all the users
  txPSDU = cell(1, numUsers);
  psduLength = getPSDULength(cfgMU); % PSDU length in bytes

  for i=1:numUsers
    txPSDU{i} = randi([0 1], psduLength(i)*8,1);
  end

  tx = wlanWaveformGenerator(txPSDU,cfgMU);

  txPad = [tx; zeros(2000,cfgMU.NumTransmitAntennas)];

  % Pass through a fading indoor TGax channel
  rx = tgaxChannel(txPad);

  pre_noise = rx;

  for u = 1:numUsers
    % reset wave per user
    rx = pre_noise;

    % -----------------------------------------------------------------------------
    cfgRx = wlanHERecoveryConfig();
    cfgRx.ChannelBandwidth = chanBW;
    cfgRx.GuardInterval = guardInterval;
    cfgRx.PacketFormat = 'HE-MU';

    ind = wlanFieldIndices(cfgRx);
    % -----------------------------------------------------------------------------

    % Convert the SNR per active subcarrier to system SNR to account for
    % noise energy in nulls
    packetSNR = convertSNR(snr(u),"snrsc","snr",...
      FFTLength=ofdmInfo{1}.FFTLength,...
      NumActiveSubcarriers=sum(cellfun(@(x) x.NumTones, ofdmInfo)));

    % Pass the waveform through AWGN channel
    rx = awgn(rx,packetSNR, 'measured');
    
    % -----------------------------------------------------------------------------
    coarsePktOffset = wlanPacketDetect(rx, chanBW);

    if isempty(coarsePktOffset)
      % packet is not received successfully
      stats = stats.update_metrics(u, "not_detected")
      continue;
    end

    rxLSTF = rx(coarsePktOffset+(ind.LSTF(1):ind.LSTF(2)), :);
    coarseFreqOffset = wlanCoarseCFOEstimate(rxLSTF, chanBW);
    rx = frequencyOffset(rx, sr, -coarseFreqOffset);

    searchBufferLLTF = rx(coarsePktOffset+(ind.LSTF(1):ind.LSIG(2)),:);
    finePktOffset = wlanSymbolTimingEstimate(searchBufferLLTF,chanBW);

    pktOffset = coarsePktOffset + finePktOffset;

    if pktOffset>50
      stats = stats.update_metrics(u, "timing_error")
      continue;
    end

    % -----------------------------------------------------------------------------
    
    % remove fine offset
    rxLLTF = rx(pktOffset+(ind.LLTF(1):ind.LLTF(2)),:);
    fineFreqOff = wlanFineCFOEstimate(rxLLTF,chanBW);
    rx = frequencyOffset(rx,sr,-fineFreqOff);

    rxLLTF = rx(pktOffset+(ind.LLTF(1):ind.LLTF(2)),:);
    lltfDemod = wlanLLTFDemodulate(rxLLTF,chanBW);
    lltfChanEst = wlanLLTFChannelEstimate(lltfDemod,chanBW);
    noiseVar = wlanLLTFNoiseEstimate(lltfDemod);

    % -----------------------------------------------------------------------------

    % Extract L-SIG and RL-SIG fields
    rxLSIG = rx(pktOffset+(ind.LSIG(1):ind.RLSIG(2)),:);

    % OFDM demodulate
    helsigDemod = wlanHEDemodulate(rxLSIG,'L-SIG',chanBW);

    % Estimate CPE and phase correct symbols
    helsigDemod = wlanHETrackPilotError(helsigDemod,lltfChanEst,cfgRx,'L-SIG');

    % Estimate channel on extra 4 subcarriers per subchannel and create full
    % channel estimate
    preheInfo = wlanHEOFDMInfo('L-SIG',chanBW);
    preHEChanEst = wlanPreHEChannelEstimate(helsigDemod,lltfChanEst,chanBW);

    % Average L-SIG and RL-SIG before equalization
    helsigDemod = mean(helsigDemod,2);

    % -----------------------------------------------------------------------------

    [eqLSIGSym,csi] = wlanHEEqualize(helsigDemod(preheInfo.DataIndices,:,:), ...
      preHEChanEst(preheInfo.DataIndices,:,:),noiseVar,cfgRx,'L-SIG');

    % Decode L-SIG field
    [~,failCheck,lsigInfo] = wlanLSIGBitRecover(eqLSIGSym,noiseVar,csi);

    if failCheck
      stats = stats.update_metrics(u, "failCheck")
      continue;
    end

    lsigLength = lsigInfo.Length;
    cfgRx.LSIGLength = lsigLength;

    RXTime = ceil((lsigLength + 3)/3) * 4 + 20; % In microseconds
    numRxSamples = round(RXTime * 1e-6 * sr);   % Number of samples in time

    % -----------------------------------------------------------------------------
    rxSIGA = rx(pktOffset+(ind.HESIGA(1):ind.HESIGA(2)),:);
    sigaDemod = wlanHEDemodulate(rxSIGA,'HE-SIG-A',chanBW);
    hesigaDemod = wlanHETrackPilotError(sigaDemod,preHEChanEst,cfgRx,'HE-SIG-A');

    % Equalize data carrying subcarriers, merging 20 MHz subchannels
    preheInfo = wlanHEOFDMInfo('HE-SIG-A',chanBW);
    [eqSIGASym,csi] = wlanHEEqualize(hesigaDemod(preheInfo.DataIndices,:,:), ...
      preHEChanEst(preheInfo.DataIndices,:,:), ...
      noiseVar,cfgRx,'HE-SIG-A');
    % Recover HE-SIG-A bits
    [sigaBits,failCRC] = wlanHESIGABitRecover(eqSIGASym,noiseVar,csi);

    if all(failCRC)
      stats = stats.update_metrics(u, "fail_crc_a");
      continue;
    end

    % -----------------------------------------------------------------------------
    try
      cfgRx = interpretHESIGABits(cfgRx,sigaBits);
    catch
      stats = stats.update_metrics(u, "siga_interpret_fail");
      continue;
    end

    % disp(cfgRx);
    if ~cfgRx.SIGBCompression
      % fprintf(' Decoding HE-SIG-B common field...\n');
      s = getSIGBLength(cfgRx);
      % Get common field symbols. The start of HE-SIG-B field is known
      rxSym = rx(pktOffset+(double(ind.HESIGA(2))+(1:s.NumSIGBCommonFieldSamples)),:);
      % Decode HE-SIG-B common field
      try
        [status,cfgRx] = heSIGBCommonFieldDecode(rxSym,preHEChanEst,noiseVar,cfgRx);
      catch 
        stats = stats.update_metrics(u, 'sigb_decode_fail');
        continue;
      end

      if ~strcmp(status, 'Success')
          stats = stats.update_metrics(u, 'sigb_common_fail');
          continue;
      end

      % updated
      ind = wlanFieldIndices(cfgRx);
    end

    rxSIGB = rx(pktOffset+(ind.HESIGB(1):ind.HESIGB(2)),:);
    % fprintf(' Decoding HE-SIG-B user field... \n');
    % Decode HE-SIG-B user field
    try
    [failCRC,cfgUsers] = heSIGBUserFieldDecode(rxSIGB,preHEChanEst,noiseVar,cfgRx);
    catch 
      stats = stats.update_metrics(u, 'sigb_user_fail');
      continue;
    end

    if all(failCRC)
      stats = stats.update_metrics(u, "fail_crc")
      continue;
    end
    if numel(cfgUsers) < numUsers
        stats = stats.update_metrics(u, 'sigb_user_fail');
        continue;
    end

    user = cfgUsers{u};

    heInfo = wlanHEOFDMInfo('HE-Data',chanBW,user.GuardInterval,[user.RUSize user.RUIndex]);

    % HE-LTF demodulation and channel estimation
    rxHELTF = rx(pktOffset+(ind.HELTF(1):ind.HELTF(2)),:);
    heltfDemod = wlanHEDemodulate(rxHELTF,'HE-LTF',user);
    try
      [chanEst,pilotEst] = wlanHELTFChannelEstimate(heltfDemod,user);
    catch
      stats = stats.update_metrics(u, 'channel_est_fail');
      continue;
    end

    if pktOffset + ind.HEData(2) > size(rx, 1)
      stats = stats.update_metrics(u, 'buffer_overflow');
      continue;
    end
    % HE-Data demodulation with pilot phase and time tracking
    % Account for extra samples when extracting data field from the packet
    % for sample rate offset tracking. Extra samples may be required if the
    % receiver clock is significantly faster than the transmitter.
    rxData = rx(pktOffset+(ind.HEData(1):ind.HEData(2)),:);
    demodSym = wlanHEDemodulate(rxData, 'HE-Data',user);
    demodSym = wlanHETrackPilotError(demodSym, chanEst, user, 'HE-Data');

    % Estimate noise power in HE fields
    demodPilotSym = demodSym(heInfo.PilotIndices,:,:);
    nVarEst = wlanHEDataNoiseEstimate(demodPilotSym,pilotEst,user);

    % Equalize
    [eqSym,csi] = wlanHEEqualize(demodSym,chanEst,nVarEst,user,'HE-Data');

    % Discard pilot subcarriers
    eqSymUser = eqSym(heInfo.DataIndices,:,:);
    csiData = csi(heInfo.DataIndices,:);

    % Demap and decode bits
    rxPSDU = wlanHEDataBitRecover(eqSymUser,nVarEst,csiData,user,LDPCDecodingMethod='norm-min-sum',EarlyTermination=true);

    % fprintf('u=%d: size(chanEst)=%s\n', u, mat2str(size(chanEst)));
    packetError = ~isequal(txPSDU{u}, rxPSDU);

    if packetError
      stats = stats.update_metrics(u, "decode_error");
    else
      stats = stats.update_metrics(u, "none");
    end

    % TODO:
  end
end
