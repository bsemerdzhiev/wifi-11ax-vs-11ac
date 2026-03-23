classdef SimulationResults
    properties
        num_errors
        total_transmissions
        num_users
    end
    
    methods
        function obj = SimulationResults(numUsers)
            obj.num_errors          = zeros(1, numUsers);
            obj.total_transmissions = zeros(1, numUsers);
            obj.num_users           = numUsers;
        end

        function obj = update_metrics(obj, u, drop_reasons)
          if drop_reasons ~= "none"
            obj.num_errors(u)       = obj.num_errors(u) + 1;
          end
          obj.total_transmissions(u) = obj.total_transmissions(u) + 1;
        end
    end
end
