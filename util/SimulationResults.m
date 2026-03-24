classdef SimulationResults
    properties
        num_errors
        total_transmissions
        num_users
        total_time
        sent_bits
    end
    
    methods
        function obj = SimulationResults(numUsers)
            obj.num_errors          = zeros(1, numUsers);
            obj.total_transmissions = zeros(1, numUsers);
            obj.num_users           = numUsers;
            obj.total_time          = zeros(1, numUsers);
            obj.sent_bits           = zeros(1, numUsers);
        end

        function obj = update_metrics(obj, u, drop_reasons, tx_time, sent_bits)
          if drop_reasons ~= "none"
            obj.num_errors(u)       = obj.num_errors(u) + 1;
          end
          obj.sent_bits           = obj.sent_bits + sent_bits;
          obj.total_time             = obj.total_time + tx_time;
          obj.total_transmissions(u) = obj.total_transmissions(u) + 1;
        end
    end
end
