% https://nl.mathworks.com/help/wlan/ug/recovery-procedure-for-an-802-11ax-packet.html#HESignalRecoveryExample-13
% extensively followed when writing the code for the simulation

cfgMU = wlanHEMUConfig(112);

display(cfgMU);
numRx = 2; % Number of receive antennas
numTx = 2;

cfgMU.NumTransmitAntennas = numTx;

% Configure RU 1 and user 1
cfgMU.RU{1}.SpatialMapping = 'Fourier';
cfgMU.User{1}.STAID = 1;
cfgMU.User{1}.APEPLength = 1e3;
cfgMU.User{1}.MCS = 5;
cfgMU.User{1}.NumSpaceTimeStreams = 1;
cfgMU.User{1}.ChannelCoding = 'LDPC';

% Configure RU 2 and user 2
cfgMU.RU{2}.SpatialMapping = 'Fourier';
cfgMU.User{2}.STAID = 2;
cfgMU.User{2}.APEPLength = 500;
cfgMU.User{2}.MCS = 4;
cfgMU.User{2}.NumSpaceTimeStreams = 1;
cfgMU.User{2}.ChannelCoding = 'BCC';

% Configure RU 3 and user 1
cfgMU.RU{3}.SpatialMapping = 'Fourier';
cfgMU.User{3}.STAID = 3;
cfgMU.User{3}.APEPLength = 100;
cfgMU.User{3}.MCS = 2;
cfgMU.User{3}.NumSpaceTimeStreams = 1;
cfgMU.User{3}.ChannelCoding = 'BCC';

% Configure RU 3 and user 2
cfgMU.RU{4}.SpatialMapping = 'Fourier';
cfgMU.User{4}.STAID = 4;
cfgMU.User{4}.APEPLength = 500;
cfgMU.User{4}.MCS = 3;
cfgMU.User{4}.NumSpaceTimeStreams = 1;
cfgMU.User{4}.ChannelCoding = 'LDPC';

% Specify propagation channel
delayProfile = 'Model-D'; % TGax channel delay profile

showAllocation(cfgMU);

guardInterval = cfgMU.GuardInterval; % in us

% cfgMU.GuardInterval = guardIntval;

chanBW = cfgMU.ChannelBandwidth;
sr = wlanSampleRate(cfgMU);

% set up the channel
tgaxChannel = wlanTGaxChannel();

tgaxChannel.ChannelBandwidth = chanBW;
tgaxChannel.DelayProfile = 'Model-B';
tgaxChannel.SampleRate = sr;

% set the channel number of tx/rx antennas
tgaxChannel.NumTransmitAntennas = numTx;
tgaxChannel.NumReceiveAntennas = numRx;

% list of noises
snr = 5:5:20;

maxNumErrors = 50;
maxNumPackets = 100;

numSNR = numel(snr); % Number of SNR points
packetErrorRate = zeros(numSNR,numel(cfgMU.User));

ofdmInfo = cell(1, numel(cfgMU.RU));

for i=1:numel(cfgMU.RU)
  ofdmInfo{i} = wlanHEOFDMInfo('HE-Data',cfgMU, i);
end

% parfor isnr = 1:numSNR % Use 'parfor' to speed up the simulation
for isnr = 1:numSNR
  % Set random substream index per iteration to ensure that each
  % iteration uses a repeatable set of random numbers
  stream = RandStream('combRecursive',Seed=99);
  stream.Substream = isnr;
  RandStream.setGlobalStream(stream);

  % Convert the SNR per active subcarrier to system SNR to account for
  % noise energy in nulls
  packetSNR = convertSNR(snr(isnr),"snrsc","snr",...
    FFTLength=ofdmInfo{1}.FFTLength,...
    NumActiveSubcarriers=sum(cellfun(@(x) x.NumTones, ofdmInfo)));

  % Loop to simulate multiple packets
  numPacketErrors = zeros(1, numel(cfgMU.User));
  numPkt = ones(1, numel(cfgMU.User)); % Index of packet transmitted
  while numPkt(1)<=maxNumPackets

    reset(tgaxChannel); % Reset channel for different realization
    cfgRx = wlanHERecoveryConfig();
    cfgRx.ChannelBandwidth = chanBW;
    cfgRx.GuardInterval = guardInterval;
    cfgRx.PacketFormat = 'HE-MU';

    ind = wlanFieldIndices(cfgRx);

    % sends packets to all the users
    txPSDU = cell(1, numel(cfgMU.User));
    psduLength = getPSDULength(cfgMU); % PSDU length in bytes

    for i=1:numel(cfgMU.User)
      txPSDU{i} = randi([0 1], psduLength(i)*8,1);
    end

    tx = wlanWaveformGenerator(txPSDU,cfgMU);

    txPad = [tx; zeros(2500,cfgMU.NumTransmitAntennas)];

    % Pass through a fading indoor TGax channel
    rx = tgaxChannel(txPad);

    % Pass the waveform through AWGN channel
    rx = awgn(rx,packetSNR, 'measured');

    coarsePktOffset = wlanPacketDetect(rx, chanBW);

    if isempty(coarsePktOffset)
      for i=1:numel(cfgMU.User)
        numPacketErrors(i) = numPacketErrors(i) + 1;
        numPkt(i) = numPkt(i) + 1;
      end
      continue;
    end

    rxLSTF = rx(coarsePktOffset+(ind.LSTF(1):ind.LSTF(2)), :);
    coarseFreqOffset = wlanCoarseCFOEstimate(rxLSTF, chanBW);
    rx = frequencyOffset(rx, sr, -coarseFreqOffset);

    searchBufferLLTF = rx(coarsePktOffset+(ind.LSTF(1):ind.LSIG(2)),:);
    finePktOffset = wlanSymbolTimingEstimate(searchBufferLLTF,chanBW);

    pktOffset = coarsePktOffset + finePktOffset;

    % remove fine offset
    rxLLTF = rx(pktOffset+(ind.LLTF(1):ind.LLTF(2)),:);
    fineFreqOff = wlanFineCFOEstimate(rxLLTF,chanBW);
    rx = frequencyOffset(rx,sr,-fineFreqOff);

    rxLLTF = rx(pktOffset+(ind.LLTF(1):ind.LLTF(2)),:);
    lltfDemod = wlanLLTFDemodulate(rxLLTF,chanBW);
    lltfChanEst = wlanLLTFChannelEstimate(lltfDemod,chanBW);
    noiseVar = wlanLLTFNoiseEstimate(lltfDemod);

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

    % Equalize data carrying subcarriers, merging 20 MHz subchannels
    [eqLSIGSym,csi] = wlanHEEqualize(helsigDemod(preheInfo.DataIndices,:,:), ...
      preHEChanEst(preheInfo.DataIndices,:,:),noiseVar,cfgRx,'L-SIG');

    % Decode L-SIG field
    [~,failCheck,lsigInfo] = wlanLSIGBitRecover(eqLSIGSym,noiseVar,csi);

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

    % Perform the CRC on HE-SIG-A bits
    if failCRC
      % disp(' ** HE-SIG-A CRC fail **');
    else
      % disp(' HE-SIG-A CRC pass');
    end

    % -----------------------------------------------------------------------------
    cfgRx = interpretHESIGABits(cfgRx,sigaBits);

    % disp(cfgRx);
    if ~cfgRx.SIGBCompression
      % fprintf(' Decoding HE-SIG-B common field...\n');
      s = getSIGBLength(cfgRx);
      % Get common field symbols. The start of HE-SIG-B field is known
      rxSym = rx(pktOffset+(double(ind.HESIGA(2))+(1:s.NumSIGBCommonFieldSamples)),:);
      % Decode HE-SIG-B common field
      [status,cfgRx] = heSIGBCommonFieldDecode(rxSym,preHEChanEst,noiseVar,cfgRx);

      % CRC on HE-SIG-B content channels
      if strcmp(status,'Success')
        % fprintf('  HE-SIG-B (common field) CRC pass\n');
      elseif strcmp(status,'ContentChannel1CRCFail')
        % fprintf('  ** HE-SIG-B CRC fail for content channel-1\n **');
      elseif strcmp(status,'ContentChannel2CRCFail')
        % fprintf('  ** HE-SIG-B CRC fail for content channel-2\n **');
      elseif any(strcmp(status,{'UnknownNumUsersContentChannel1','UnknownNumUsersContentChannel2'}))
        error('  ** Unknown packet length, discard packet\n **');
      else
        % Discard the packet if all HE-SIG-B content channels fail
        error('  ** HE-SIG-B CRC fail **');
      end
      % Update field indices as the number of HE-SIG-B symbols are
      % updated
      ind = wlanFieldIndices(cfgRx);
    end

    rxSIGB = rx(pktOffset+(ind.HESIGB(1):ind.HESIGB(2)),:);
    % fprintf(' Decoding HE-SIG-B user field... \n');
    % Decode HE-SIG-B user field
    [failCRC,cfgUsers] = heSIGBUserFieldDecode(rxSIGB,preHEChanEst,noiseVar,cfgRx);

    % CRC on HE-SIG-B users
    if ~all(failCRC)
      % fprintf('  HE-SIG-B (user field) CRC pass\n\n');
      numUsers = numel(cfgUsers);
    elseif all(failCRC)
      % Discard the packet if all users fail the CRC
      error('  ** HE-SIG-B CRC fail for all users **');
    else
      % fprintf('  ** HE-SIG-B CRC fail for at least one user\n **');
      % Only process users with valid CRC
      numUsers = numel(cfgUsers);
    end

    totalError = zeros(1, numel(cfgMU.User));
    for u = 1:numel(cfgMU.User)
      user = cfgUsers{u};

      heInfo = wlanHEOFDMInfo('HE-Data',chanBW,user.GuardInterval,[user.RUSize user.RUIndex]);

      % HE-LTF demodulation and channel estimation
      rxHELTF = rx(pktOffset+(ind.HELTF(1):ind.HELTF(2)),:);
      heltfDemod = wlanHEDemodulate(rxHELTF,'HE-LTF',user);
      [chanEst,pilotEst] = wlanHELTFChannelEstimate(heltfDemod,user);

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

      packetError = ~isequal(txPSDU{u}, rxPSDU);
      totalError(u) = totalError(u) | packetError;
    end

    for i=1:numel(cfgMU.User)
      numPacketErrors(i) = numPacketErrors(i)+totalError(i);
      numPkt(i) = numPkt(i)+1;
    end
  end

  for i=1:numel(cfgMU.User)
    % Calculate packet error rate (PER) at SNR point
    packetErrorRate(isnr, i) = numPacketErrors(i)/(numPkt(i)-1);
    disp(['MCS ' num2str(cfgMU.User{i}.MCS) ','...
      ' SNR ' num2str(snr(isnr)) ...
      ' completed after ' num2str(numPkt-1) ' packets,'...
      ' PER:' num2str(packetErrorRate(isnr, i))]);
  end
end

figure;
hold on;
grid on;
colors = lines(numel(cfgMU.User));

legendEntries = {};
for u = 1:numel(cfgMU.User)
  semilogy(snr, packetErrorRate(:, u), "-*", "Color", colors(u,:));
  legendEntries{end+1} = sprintf("User %d MCS %d", u, cfgMU.User{u}.MCS);
end

xlabel("SNR (dB)");
ylabel("PER");
legend(legendEntries);
