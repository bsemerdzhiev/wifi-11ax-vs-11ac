function simulate_system_level()
  link_cfg = struct();
  link_cfg.NumTransmitAntennas = 2;
  link_cfg.NumReceiveAntennas = 2;
  link_cfg.GuardInterval = 0.8;

  numUsers = 4;

  user_cfg = struct();

  user_cfg(1).APEPLength          = 1400;
  user_cfg(1).MCS                 = 6;
  user_cfg(1).ChannelCoding       = 'LDPC';
  user_cfg(1).NumSpaceTimeStreams  = 1;
  user_cfg(1).traffic             = 'video';

  % data user
  user_cfg(2).APEPLength          = 1000;
  user_cfg(2).MCS                 = 4;
  user_cfg(2).ChannelCoding       = 'LDPC';
  user_cfg(2).NumSpaceTimeStreams  = 1;
  user_cfg(2).traffic             = 'data';

  % voice user
  user_cfg(3).APEPLength          = 100;
  user_cfg(3).MCS                 = 2;
  user_cfg(3).ChannelCoding       = 'LDPC';
  user_cfg(3).NumSpaceTimeStreams  = 1;
  user_cfg(3).traffic             = 'voice';

  % IoT user - far from AP, very robust
  user_cfg(4).APEPLength          = 50;
  user_cfg(4).MCS                 = 0;
  user_cfg(4).ChannelCoding       = 'LDPC';
  user_cfg(4).NumSpaceTimeStreams  = 1;
  user_cfg(4).traffic             = 'iot';

  % set up the channel
  tgaxChannel = wlanTGaxChannel();

  tgaxChannel.ChannelBandwidth = chanBW;
  tgaxChannel.DelayProfile = 'Model-B';
  tgaxChannel.SampleRate = sr;

  % set the channel number of tx/rx antennas
  tgaxChannel.NumTransmitAntennas = numTx;
  tgaxChannel.NumReceiveAntennas = numRx;

  results_mu = SimulationResults(numUsers);
  snr = [10, 15, 12, 14]

  transmissions = 10;

  for trn=1:transmissions
    if results_mu.total_transmissions == transmissions
      break;
    end
    downlink_mu(link_cfg, user_cfg, numUsers, tgaxChannel, results_mu, snr);
  end
end
