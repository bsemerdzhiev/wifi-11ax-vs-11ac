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


  snr_list = 0:2:54;

  per_for_isnr = zeros(numel(snr_list), numUsers);

  transmissions = 100;
  for i=1:numel(snr_list)
    results_mu = SimulationResults(numUsers);
    wanted_snr = snr_list(i)

    snr = [wanted_snr, wanted_snr, wanted_snr, wanted_snr, wanted_snr, wanted_snr, wanted_snr, wanted_snr, wanted_snr]
    for trn=1:transmissions
      if results_mu.total_transmissions(1) == transmissions
        break;
      end
      reset(tgaxChannel);

      results_mu = downlink_mu(cfgMU, link_cfg, user_cfg, numUsers, tgaxChannel, results_mu, snr);
    end
    for c_u=1:numUsers
      per_for_isnr(i, c_u) = results_mu.num_errors(c_u)/results_mu.total_transmissions(c_u);
    end
  end

  figure;
  hold on;
  grid on;

  colors     = lines(numUsers);
  user_names = {'Video (MCS9)', 'Data (MCS4)', 'Voice (MCS2)', 'IoT (MCS0)', ...
              'Video (MCS7)', 'Data (MCS5)', 'Voice (MCS3)', 'IoT (MCS1)', ...
              'Video (MCS6)'};

  for u = 1:numUsers
      per_plot = max(per_for_isnr, 1e-3);
      semilogy(snr_list, per_plot(:, u), '-o', ...
          'Color', colors(u,:), ...
          'LineWidth', 1.5, ...
          'DisplayName', user_names{u});
  end

  xlabel('SNR (dB)');
  ylabel('PER');
  title('PER vs SNR per User — OFDMA Downlink');
  legend('Location', 'southwest');
  ylim([1e-3 1]);

  release(tgaxChannel);

  tgaxChannel.ChannelBandwidth = 'CBW20';
  tgaxChannel.SampleRate = 20e6;

  per_for_isnr = zeros(numel(snr_list), numUsers);

  transmissions = 100;
  for i=1:numel(snr_list)
    results_su = SimulationResults(numUsers);
    wanted_snr = snr_list(i)

    snr = [wanted_snr, wanted_snr, wanted_snr, wanted_snr, wanted_snr, wanted_snr, wanted_snr, wanted_snr, wanted_snr]
    for trn=1:transmissions
      if results_su.total_transmissions(1) == transmissions
        break;
      end
      for c_u=1:numUsers
        reset(tgaxChannel);
        results_su = downlink_su(link_cfg, user_cfg(c_u), tgaxChannel, results_su, wanted_snr, c_u, 1);
      end
    end
    for c_u=1:numUsers
      per_for_isnr(i, c_u) = results_su.num_errors(c_u)/results_su.total_transmissions(c_u);
    end
  end

  figure;
  hold on;
  grid on;

  for u = 1:numUsers
      per_plot = max(per_for_isnr, 1e-3);
      semilogy(snr_list, per_plot(:, u), '-o', ...
          'Color', colors(u,:), ...
          'LineWidth', 1.5, ...
          'DisplayName', user_names{u});
  end

  xlabel('SNR (dB)');
  ylabel('PER');
  title('PER vs SNR per User — SU Downlink');
  legend('Location', 'southwest');
  ylim([1e-3 1]);
end

