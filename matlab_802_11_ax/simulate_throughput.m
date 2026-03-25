function simulate_physical_layer_different_models()
  link_cfg = struct();
  link_cfg.NumTransmitAntennas = 1;
  link_cfg.NumReceiveAntennas = 1;
  link_cfg.GuardInterval = 0.8;

  numUsers = 9;

  %----------------------------------------------------------------------

  user_cfg = struct();

  % user 1 - heavy data
  user_cfg(1).APEPLength          = 600;
  user_cfg(1).MCS                 = 7;
  user_cfg(1).ChannelCoding       = 'LDPC';
  user_cfg(1).NumSpaceTimeStreams  = 1;
  user_cfg(1).traffic             = 'video';
  user_cfg(1).p_arrival           = 0.85;

  % user 2 - data
  user_cfg(2).APEPLength          = 400;
  user_cfg(2).MCS                 = 5;
  user_cfg(2).ChannelCoding       = 'LDPC';
  user_cfg(2).NumSpaceTimeStreams  = 1;
  user_cfg(2).traffic             = 'data';
  user_cfg(2).p_arrival           = 0.75;

  % user 3 - light data
  user_cfg(3).APEPLength          = 200;
  user_cfg(3).MCS                 = 4;
  user_cfg(3).ChannelCoding       = 'LDPC';
  user_cfg(3).NumSpaceTimeStreams  = 1;
  user_cfg(3).traffic             = 'data';
  user_cfg(3).p_arrival           = 0.65;

  % user 4 - voice
  user_cfg(4).APEPLength          = 100;
  user_cfg(4).MCS                 = 2;
  user_cfg(4).ChannelCoding       = 'LDPC';
  user_cfg(4).NumSpaceTimeStreams  = 1;
  user_cfg(4).traffic             = 'voice';
  user_cfg(4).p_arrival           = 0.50;

  % user 5 - heavy data
  user_cfg(5).APEPLength          = 600;
  user_cfg(5).MCS                 = 7;
  user_cfg(5).ChannelCoding       = 'LDPC';
  user_cfg(5).NumSpaceTimeStreams  = 1;
  user_cfg(5).traffic             = 'video';
  user_cfg(5).p_arrival           = 0.85;

  % user 6 - data
  user_cfg(6).APEPLength          = 400;
  user_cfg(6).MCS                 = 5;
  user_cfg(6).ChannelCoding       = 'LDPC';
  user_cfg(6).NumSpaceTimeStreams  = 1;
  user_cfg(6).traffic             = 'data';
  user_cfg(6).p_arrival           = 0.70;

  % user 7 - light data
  user_cfg(7).APEPLength          = 600;
  user_cfg(7).MCS                 = 3;
  user_cfg(7).ChannelCoding       = 'LDPC';
  user_cfg(7).NumSpaceTimeStreams  = 1;
  user_cfg(7).traffic             = 'data';
  user_cfg(7).p_arrival           = 0.55;

  % user 8 - voice
  user_cfg(8).APEPLength          = 100;
  user_cfg(8).MCS                 = 2;
  user_cfg(8).ChannelCoding       = 'LDPC';
  user_cfg(8).NumSpaceTimeStreams  = 1;
  user_cfg(8).traffic             = 'voice';
  user_cfg(8).p_arrival           = 0.45;

  % user 9 - data
  user_cfg(9).APEPLength          = 300;
  user_cfg(9).MCS                 = 4;
  user_cfg(9).ChannelCoding       = 'LDPC';
  user_cfg(9).NumSpaceTimeStreams  = 1;
  user_cfg(9).traffic             = 'data';
  user_cfg(9).p_arrival           = 0.65;  

  %----------------------------------------------------------------------

  sigma_list = 0:3:30;
  base_snr = 40;
  nRealizations = 10;
  transmissions = 700;

  % precompute all SNR realizations before parfor
  snr_draws = zeros(numel(sigma_list), nRealizations, numUsers);
  for i = 1:numel(sigma_list)
      for r = 1:nRealizations
          snr_draws(i, r, :) = base_snr + randn(1, numUsers) * sigma_list(i);
      end
  end

  mu_tpt_for_isnr = zeros(numel(sigma_list), numUsers);
  jfi_mu = zeros(numel(sigma_list), 1);

  parfor i=1:numel(sigma_list)
    cfgMU = wlanHEMUConfig(0);

    cfgMU.NumTransmitAntennas = link_cfg.NumTransmitAntennas;

    % Configure RU 1 and user 1
    for j=1:numel(cfgMU.RU)
      cfgMU.RU{j}.SpatialMapping = 'Fourier';
    end

    for c_u=1:numUsers
      cfgMU.User{c_u}.STAID = c_u;
      cfgMU.User{c_u}.APEPLength = user_cfg(c_u).APEPLength;
      cfgMU.User{c_u}.MCS = user_cfg(c_u).MCS;

      cfgMU.User{c_u}.NumSpaceTimeStreams = user_cfg(c_u).NumSpaceTimeStreams;
      cfgMU.User{c_u}.ChannelCoding = user_cfg(c_u).ChannelCoding;
    end
    
    cfgMU.GuardInterval = link_cfg.GuardInterval;

    % set up the channel
    tgaxChannel = wlanTGaxChannel();

    tgaxChannel.DelayProfile = 'Model-D';

    tgaxChannel.ChannelBandwidth = 'CBW20';
    tgaxChannel.SampleRate = 20e6;

    % set the channel number of tx/rx antennas
    tgaxChannel.NumTransmitAntennas = link_cfg.NumTransmitAntennas;
    tgaxChannel.NumReceiveAntennas = link_cfg.NumReceiveAntennas;

    %----------------------------------------------------------------------

    cur_sigma = sigma_list(i);
    local_tpt = zeros(1, numUsers); % local accumulator

    for realizations=1:nRealizations
      results_mu = SimulationResults(numUsers);

      snr_for_users = snr_draws(i, realizations, :);
      for trn=1:transmissions
        % decide who will transmit  this transmission opportunity
        for c_u=1:numUsers
          if rand() <= user_cfg(c_u).p_arrival 
            cfgMU.User{c_u}.APEPLength = user_cfg(c_u).APEPLength;
            cfgMU.User{c_u}.MCS = user_cfg(c_u).MCS;
          else
            cfgMU.User{c_u}.APEPLength = 1;
            cfgMU.User{c_u}.MCS = 0;
          end
        end

        reset(tgaxChannel);
        results_mu = downlink_mu(cfgMU, link_cfg, user_cfg, numUsers, tgaxChannel, results_mu, snr_for_users);
      end
      for c_u=1:numUsers
        local_tpt(c_u) = local_tpt(c_u) + ((results_mu.sent_bits(c_u) / (results_mu.total_time / numUsers)) * 1e-6);
      end
    end
    local_tpt = local_tpt / nRealizations;
    mu_tpt_for_isnr(i, :) = local_tpt;

    x = mu_tpt_for_isnr(i, :);
    if sum(x.^2) == 0
      jfi_mu(i) = 1;
    else
      jfi_mu(i) = sum(x)^2 / (numUsers * sum(x.^2));
    end
    fprintf("Finished calculating sigma %d in MU loop", sigma_list(i));
  end

  total_tpt_mu = sum(mu_tpt_for_isnr, 2);

  %----------------------------------------------------------------------

  su_tpt_for_isnr = zeros(numel(sigma_list), numUsers);
  jfi_su = zeros(numel(sigma_list), 1);

  parfor i=1:numel(sigma_list)
    % set up the channel
    tgaxChannel = wlanTGaxChannel();

    tgaxChannel.DelayProfile = 'Model-D';

    tgaxChannel.ChannelBandwidth = 'CBW20';
    tgaxChannel.SampleRate = 20e6;

    % set the channel number of tx/rx antennas
    tgaxChannel.NumTransmitAntennas = link_cfg.NumTransmitAntennas;
    tgaxChannel.NumReceiveAntennas = link_cfg.NumReceiveAntennas;

    %----------------------------------------------------------------------

    cur_sigma = sigma_list(i);
    local_tpt = zeros(1, numUsers); % local accumulator

    for realizations=1:nRealizations
      results_su = SimulationResults(numUsers);

      snr_for_users = snr_draws(i, realizations, :);

      for trn=1:transmissions
        chosen_user = 0;

        for c_u=1:numUsers
          if rand() <= user_cfg(c_u).p_arrival 
            if chosen_user == 0 || snr_for_users(c_u) > snr_for_users(chosen_user)
              chosen_user = c_u;
            end
          end
        end

        should_transmit = 0;
        user_to_transmit = 1;

        if chosen_user > 0
          should_transmit = 1;
          user_to_transmit = chosen_user;
        end

        results_su = downlink_su(link_cfg, user_cfg(user_to_transmit), tgaxChannel, results_su, snr_for_users(user_to_transmit), user_to_transmit, should_transmit);
      end

      for c_u=1:numUsers
        local_tpt(c_u) = local_tpt(c_u) + ((results_su.sent_bits(c_u) / results_su.total_time) * 1e-6);
      end
    end

    local_tpt = local_tpt / nRealizations;
    su_tpt_for_isnr(i, :) = local_tpt;

    x = su_tpt_for_isnr(i, :);
    if sum(x.^2) == 0
      jfi_su(i) = 1;
    else
      jfi_su(i) = sum(x)^2 / (numUsers * sum(x.^2));
    end

    fprintf("Finished calculating sigma %d in SU loop", sigma_list(i));
  end
  total_tpt_su = sum(su_tpt_for_isnr, 2);

  figure;
  plot(sigma_list, total_tpt_mu, '-o', 'LineWidth', 1.5, 'DisplayName', 'MU-OFDMA');
  hold on;
  plot(sigma_list, total_tpt_su, '-s', 'LineWidth', 1.5, 'DisplayName', 'SU');
  xlabel('SNR (dB)');
  ylabel('Total Throughput (Mbps)');
  title('Total Network Throughput vs SNR');
  legend;
  grid on;

  figure;
  plot(sigma_list, jfi_mu, '-o', 'LineWidth', 1.5, 'DisplayName', 'MU-OFDMA');
  hold on;
  plot(sigma_list, jfi_su, '-s', 'LineWidth', 1.5, 'DisplayName', 'SU');
  xlabel('SNR (dB)');
  ylabel('Jain''s Fairness Index');
  title('Fairness vs SNR');
  ylim([0 1]);
  legend;
  grid on;
end

