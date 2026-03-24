function simulate_physical_layer_different_models()
  link_cfg = struct();
  link_cfg.NumTransmitAntennas = 1;
  link_cfg.NumReceiveAntennas = 1;
  link_cfg.GuardInterval = 0.8;

  numUsers = 9;

  %----------------------------------------------------------------------

  user_cfg = struct();

  % video user 1 - high throughput, good signal
  user_cfg(1).APEPLength          = 1400;
  user_cfg(1).MCS                 = 9;
  user_cfg(1).ChannelCoding       = 'LDPC';
  user_cfg(1).NumSpaceTimeStreams  = 1;
  user_cfg(1).traffic             = 'video';

  % data user - moderate throughput
  user_cfg(2).APEPLength          = 1000;
  user_cfg(2).MCS                 = 4;
  user_cfg(2).ChannelCoding       = 'LDPC';
  user_cfg(2).NumSpaceTimeStreams  = 1;
  user_cfg(2).traffic             = 'data';

  % voice user - small packets, low MCS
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

  % video user 2 - slightly worse signal than user 1
  user_cfg(5).APEPLength          = 1400;
  user_cfg(5).MCS                 = 7;
  user_cfg(5).ChannelCoding       = 'LDPC';
  user_cfg(5).NumSpaceTimeStreams  = 1;
  user_cfg(5).traffic             = 'video';

  % data user 2 - background download, lower priority
  user_cfg(6).APEPLength          = 1200;
  user_cfg(6).MCS                 = 5;
  user_cfg(6).ChannelCoding       = 'LDPC';
  user_cfg(6).NumSpaceTimeStreams  = 1;
  user_cfg(6).traffic             = 'data';

  % voice user 2 - similar to user 3
  user_cfg(7).APEPLength          = 100;
  user_cfg(7).MCS                 = 3;
  user_cfg(7).ChannelCoding       = 'LDPC';
  user_cfg(7).NumSpaceTimeStreams  = 1;
  user_cfg(7).traffic             = 'voice';

  % IoT user 2 - slightly better signal than user 4
  user_cfg(8).APEPLength          = 50;
  user_cfg(8).MCS                 = 1;
  user_cfg(8).ChannelCoding       = 'LDPC';
  user_cfg(8).NumSpaceTimeStreams  = 1;
  user_cfg(8).traffic             = 'iot';

  % video user 3 - moderate quality stream
  user_cfg(9).APEPLength          = 1200;
  user_cfg(9).MCS                 = 6;
  user_cfg(9).ChannelCoding       = 'LDPC';
  user_cfg(9).NumSpaceTimeStreams  = 1;
  user_cfg(9).traffic             = 'video'; 
  %----------------------------------------------------------------------

  % set up the channel
  tgaxChannel = wlanTGaxChannel();

  tgaxChannel.DelayProfile = 'Model-D';

  tgaxChannel.ChannelBandwidth = 'CBW20';
  tgaxChannel.SampleRate = 20e6;

  % set the channel number of tx/rx antennas
  tgaxChannel.NumTransmitAntennas = link_cfg.NumTransmitAntennas;
  tgaxChannel.NumReceiveAntennas = link_cfg.NumReceiveAntennas;

  %----------------------------------------------------------------------
  
  cfgMU = wlanHEMUConfig(0);

  cfgMU.NumTransmitAntennas = link_cfg.NumTransmitAntennas;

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

  %----------------------------------------------------------------------

  snr_list = 0:2:50;

  per_for_isnr = zeros(numel(snr_list), numUsers);
  mu_tpt_for_isnr = zeros(numel(snr_list), numUsers);
  jfi_mu = zeros(numel(snr_list), numUsers);

  transmissions = 100;
  for i=1:numel(snr_list)
    results_mu = SimulationResults(numUsers);
    wanted_snr = snr_list(i);

    snr = [wanted_snr, wanted_snr, wanted_snr, wanted_snr, wanted_snr, wanted_snr, wanted_snr, wanted_snr, wanted_snr];
    for trn=1:transmissions
      if results_mu.total_transmissions(1) == transmissions
        break;
      end
      reset(tgaxChannel);
      results_mu = downlink_mu(cfgMU, link_cfg, user_cfg, numUsers, tgaxChannel, results_mu, snr);
    end
    for c_u=1:numUsers
      per_for_isnr(i, c_u) = results_mu.num_errors(c_u)/results_mu.total_transmissions(c_u);
      mu_tpt_for_isnr(i, c_u) = (results_mu.sent_bits(c_u) / (results_mu.total_time(c_u))) * 1e-6;

      x = mu_tpt_for_isnr(i, :);
      jfi_mu(i) = sum(x)^2 / (numUsers * sum(x.^2));
    end
  end

  total_tpt_mu = sum(mu_tpt_for_isnr, 2);

  %----------------------------------------------------------------------
  
  release(tgaxChannel);

  tgaxChannel.ChannelBandwidth = 'CBW20';
  tgaxChannel.SampleRate = 20e6;

  %----------------------------------------------------------------------

  per_for_isnr = zeros(numel(snr_list), numUsers);
  su_tpt_for_isnr = zeros(numel(snr_list), numUsers);
  jfi_su = zeros(numel(snr_list), numUsers);

  transmissions = 100;
  for i=1:numel(snr_list)
    results_su = SimulationResults(numUsers);
    wanted_snr = snr_list(i);

    snr = [wanted_snr, wanted_snr, wanted_snr, wanted_snr, wanted_snr, wanted_snr, wanted_snr, wanted_snr, wanted_snr];
    for trn=1:transmissions
      if results_su.total_transmissions(1) == transmissions
        break;
      end
      for c_u=1:numUsers
        reset(tgaxChannel);
        results_su = downlink_su(link_cfg, user_cfg(c_u), tgaxChannel, results_su, wanted_snr, c_u);


        x = su_tpt_for_isnr(i, :);
        jfi_su(i) = sum(x)^2 / (numUsers * sum(x.^2));
      end
    end

    network_time_su = sum(results_su.total_time);
    for c_u=1:numUsers
      per_for_isnr(i, c_u) = results_su.num_errors(c_u)/results_su.total_transmissions(c_u);
      su_tpt_for_isnr(i, c_u) = (results_su.sent_bits(c_u) / network_time_su) * 1e-6;
    end
  end
  total_tpt_su = sum(su_tpt_for_isnr, 2);

  figure;
  plot(snr_list, total_tpt_mu, '-o', 'LineWidth', 1.5, 'DisplayName', 'MU-OFDMA');
  hold on;
  plot(snr_list, total_tpt_su, '-s', 'LineWidth', 1.5, 'DisplayName', 'SU');
  xlabel('SNR (dB)');
  ylabel('Total Throughput (Mbps)');
  title('Total Network Throughput vs SNR');
  legend;
  grid on;

  figure;
  plot(snr_list, jfi_mu, '-o', 'LineWidth', 1.5, 'DisplayName', 'MU-OFDMA');
  hold on;
  plot(snr_list, jfi_su, '-s', 'LineWidth', 1.5, 'DisplayName', 'SU');
  xlabel('SNR (dB)');
  ylabel('Jain''s Fairness Index');
  title('Fairness vs SNR');
  ylim([0 1]);
  legend;
  grid on;
end

