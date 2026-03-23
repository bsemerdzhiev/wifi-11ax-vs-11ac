function [ofdmDemod,cpe,peg,pilotGain] = helperTrackingOFDMDemodulate(rxData,chanEst,numOFDMSym,cfg,cfgTrack,varargin)
%helperTrackingOFDMDemodulate OFDM demodulation with pilot tracking for HE and EHT packet formats
%
%   [DATASYM,CPE,PEG,PILOTGAIN] = helperTrackingOFDMDemodulate(RXDATA,CHANEST,
%   NUMOFDMSYM,CFGSU,CFGTRACK) performs OFDM demodulation of data symbols
%   with optional pilot tracking.
%
%   DATASYM is a complex Nsd-by-Nsym-by-Nr array containing the demodulated
%   symbols at data carrying subcarriers. Nsd represents the number of data
%   subcarriers, Nsym represents the number of OFDM symbols in the Data
%   field, and Nr represents the number of receiver antennas.
%
%   CPE is a column vector of length Nsym containing the common phase error
%   between each received and expected OFDM symbol.
%
%   PEG is a column vector of length Nsym containing the phase error
%   gradient per OFDM symbol in degrees per subcarrier. This error is
%   caused by a sample rate offset between transmitter and receiver.
%
%   PILOTGAIN is an Nsym-by-Nsp array containing the gain of pilots. Nsp is
%   the number of pilot subcarriers.
%
%   RXDATA is the received time-domain Data field signal, specified as an
%   Ns-by-Nr matrix of real or complex values. Ns represents the number of
%   time-domain samples in the Data field and Nr represents the number of
%   receive antennas. Ns can be greater than the Data field length; in this
%   case additional samples at the end of RXDATA, if not required, are not
%   used. When sample rate offset tracking is enabled using the optional
%   CFTRACK argument, additional samples may be required in RXDATA. This is
%   to allow for the receiver running at a higher sample rate than the
%   transmitter and therefore more samples being required.
%
%   CHANEST is a complex Nst-by-Nsts-by-Nr array containing the channel
%   gains at active subcarriers, or a Nsp-by-Nsts-by-Nr array containing
%   the channel gains at pilot subcarriers. Nsts is the number of
%   space-time streams.
%
%   NUMOFDMSYM is the number of OFDM symbols expected.
%
%   CFGSU is a format configuration object of type <a href="matlab:help('wlanHESUConfig')">wlanHESUConfig</a>,
%   <a href="matlab:help('wlanHERecoveryConfig')">wlanHERecoveryConfig</a>, or <a href="matlab:help('wlanEHTRecoveryConfig')">wlanEHTRecoveryConfig</a>.
%
%   CFGTRACK is a pilot tracking configuration structure.
%
%   [...] = helperTrackingOFDMDemodulate(RXDATA,CHANEST,NUMOFDMSYM,CFGMU,
%   CFGTRACK,RUNUMBER) performs OFDM demodulation of data symbols with
%   optional pilot tracking for a multi-user configuration. As a multi-user
%   configuration is provided and resource unit number is required.
%
%   CFGMU is the format configuration object of type <a href="matlab:help('wlanHEMUConfig')">wlanHEMUConfig</a>, or
%   <a href="matlab:help('wlanEHTMUConfig')">wlanEHTMUConfig</a>
%
%   RUNUMBER is the RU (resource unit) number.

%   Copyright 2018-2024 The MathWorks, Inc.

% Demodulation and tracking
ruNumber = 1;
if nargin>5
    ruNumber = varargin{1};
end
if strcmp(packetFormat(cfg),'EHT-MU')
    ehtOFDMInfo = wlanEHTOFDMInfo('EHT-Data',cfg,varargin{:});
    if isa(cfg,'wlanEHTRecoveryConfig')
        numEHTSIGSyms = cfg.NumEHTSIGSymbolsSignaled; % Number of EHT-SIG symbols
        numSpaceTimeStreamsPerRU = cfg.RUTotalSpaceTimeStreams;
        ruSize = {cfg.RUSize};
    else % wlanEHTMUConfig
        allocationInfo = ruInfo(cfg);
        s = wlan.internal.ehtSIGCodingInfo(cfg);
        numEHTSIGSyms = s.NumSIGSymbols;
        numSpaceTimeStreamsPerRU = allocationInfo.NumSpaceTimeStreamsPerRU(ruNumber);
        ruSize = allocationInfo.RUSizes(ruNumber);
    end
    numUSIGSyms = 2; % Number of U-SIG symbols
    if numel(ehtOFDMInfo.PilotIndices)==size(chanEst,1)
        chanEstPilots = chanEst; % Assume channel estimate is only for pilots
    else
        chanEstPilots = chanEst(ehtOFDMInfo.PilotIndices,:,:); % Extract pilots from channel estimate
    end
    n = 0:numOFDMSym-1;
    z = 2+numEHTSIGSyms+numUSIGSyms; % Pilot symbol offset
    nsts = min(numSpaceTimeStreamsPerRU,size(chanEstPilots,2)); % Allow for single-stream or MIMO pilots
    fnRefPilots = wlan.internal.ehtPilots(ruSize{1},nsts,n,z);
    fnOFDMDedmodulate = @(x)wlan.internal.ofdmDemodulate(x,ehtOFDMInfo,cfgTrack.OFDMSymbolOffset);
    trackStr = struct('TrackPhase',cfgTrack.PilotPhaseTracking,'TrackAmplitude',cfgTrack.PilotGainTracking,'TrackTime',cfgTrack.PilotTimeTracking,'PilotTrackingWindow',cfgTrack.PilotTrackingWindow);
    [ofdmDemod,cpe,peg,pilotGain] = wirelessWaveformAnalyzer.internal.trackingOFDMDemodulate(rxData,chanEstPilots,fnRefPilots,fnOFDMDedmodulate,numOFDMSym,ehtOFDMInfo,trackStr );
else
    % Demodulation and tracking
    heOFDMInfo = wlanHEOFDMInfo('HE-Data',cfg,varargin{:});
    if isa(cfg,'wlanHERecoveryConfig')
        if strcmp(packetFormat(cfg),'HE-MU')
            numSpaceTimeStreamsPerRU = cfg.RUTotalSpaceTimeStreams;
            s = getSIGBLength(cfg);
            numSIGBSyms = s.NumSIGBSymbols; % Number of HE-SIG-B symbols
        else % SU or EXT_SU
            numSpaceTimeStreamsPerRU = cfg.NumSpaceTimeStreams;
            numSIGBSyms = 0; % Number of HE-SIG-B symbols
        end
        ruSize = cfg.RUSize;
    else % wlanHEMUConfig, wlanHESUConfig
        allocationInfo = ruInfo(cfg);
        numSpaceTimeStreamsPerRU = allocationInfo.NumSpaceTimeStreamsPerRU(ruNumber);
        if strcmp(packetFormat(cfg),'HE-MU')
            s = wlan.internal.heSIGBCodingInfo(cfg);
            numSIGBSyms = s.NumSymbols;
        else % SU or EXT_SU
            numSIGBSyms = 0; % Number of HE-SIG-B symbols
        end
        ruSize = allocationInfo.RUSizes(ruNumber);
    end
    if strcmp(packetFormat(cfg),'HE-EXT-SU')
        numSIGASyms = 4; % Number of HE-SIG-A symbols
    else % SU or MU
        numSIGASyms = 2; % Number of HE-SIG-A symbols
    end

    if numel(heOFDMInfo.PilotIndices)==size(chanEst,1)
        chanEstPilots = chanEst; % Assume channel estimate is only for pilots
    else
        chanEstPilots = chanEst(heOFDMInfo.PilotIndices,:,:); % Extract pilots from channel estimate
    end
    n = 0:numOFDMSym-1;
    z = 2+numSIGASyms+numSIGBSyms; % Pilot symbol offset
    nsts = min(numSpaceTimeStreamsPerRU,size(chanEstPilots,2)); % Allow for single-stream or MIMO pilots
    fnRefPilots = @()wlan.internal.hePilots(ruSize,nsts,n,z);
    fnOFDMDedmodulate = @(x)wlan.internal.ofdmDemodulate(x,heOFDMInfo,cfgTrack.OFDMSymbolOffset);
    trackStr = struct('TrackPhase',cfgTrack.PilotPhaseTracking,'TrackAmplitude',cfgTrack.PilotGainTracking,'TrackTime',cfgTrack.PilotTimeTracking,'PilotTrackingWindow',cfgTrack.PilotTrackingWindow);
    [ofdmDemod,cpe,peg,pilotGain] = wirelessWaveformAnalyzer.internal.trackingOFDMDemodulate(rxData,chanEstPilots,fnRefPilots,fnOFDMDedmodulate,numOFDMSym,heOFDMInfo,trackStr);
end