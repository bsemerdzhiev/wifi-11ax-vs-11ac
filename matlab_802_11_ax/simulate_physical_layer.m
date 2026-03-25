function simulate_physical_layer()
  link_cfg = struct();
  link_cfg.NumTransmitAntennas = 1;
  link_cfg.NumReceiveAntennas = 1;
  link_cfg.GuardInterval = 0.8;

  numUsers = 4;

  %----------------------------------------------------------------------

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

  %----------------------------------------------------------------------

  % set up the channel
  tgaxChannel = wlanTGaxChannel();

  tgaxChannel.ChannelBandwidth = 'CBW20';
  tgaxChannel.SampleRate = wlanSampleRate(wlanHEMUConfig(112));
  tgaxChannel.DelayProfile = 'Model-B';

  % set the channel number of tx/rx antennas
  tgaxChannel.NumTransmitAntennas = link_cfg.NumTransmitAntennas;
  tgaxChannel.NumReceiveAntennas = link_cfg.NumReceiveAntennas;

  %----------------------------------------------------------------------
  
  cfgMU = wlanHEMUConfig(112);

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
  
  snr_list = 0:2:40;

  per_for_isnr = zeros(numel(snr_list), numUsers);

  transmissions = 100;
  for i=1:numel(snr_list)
    results_mu = SimulationResults(numUsers);
    wanted_snr = snr_list(i)

    snr = [wanted_snr, wanted_snr, wanted_snr, wanted_snr]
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

  disp(per_for_isnr);
  figure;
  hold on;
  grid on;

  colors     = lines(numUsers);
  user_names = {'Video (MCS6)', 'Data (MCS4)', 'Voice (MCS2)', 'IoT (MCS0)'};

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

  tgaxChannel.ChannelBandwidth = 'CBW80';
  tgaxChannel.SampleRate = 80e6;

  per_for_isnr = zeros(numel(snr_list), numUsers);

  transmissions = 100;
  for i=1:numel(snr_list)
    results_su = SimulationResults(numUsers);
    wanted_snr = snr_list(i)

    snr = [wanted_snr, wanted_snr, wanted_snr, wanted_snr]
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

  colors     = lines(numUsers);
  user_names = {'Video (MCS6)', 'Data (MCS4)', 'Voice (MCS2)', 'IoT (MCS0)'};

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
