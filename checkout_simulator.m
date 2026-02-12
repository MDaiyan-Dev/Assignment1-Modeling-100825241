function checkout_simulator()

STORE_OPEN_MIN  = 0;
STORE_CLOSE_MIN = 9 * 60;

IA_MIN = 1;
IA_MAX = 10;

serviceTimes = [2 3 4 5 6];
serviceProbs = [0.10 0.20 0.40 0.20 0.10];

if abs(sum(serviceProbs) - 1) > 1e-12
    error('Service time probabilities must sum to 1. Current sum = %.15f', sum(serviceProbs));
end

cdf = cumsum(serviceProbs);
serviceTable = table(serviceTimes(:), serviceProbs(:), cdf(:), ...
    'VariableNames', {'ServiceTime','Probability','CDF'});

disp('SERVICE TIME DISTRIBUTION TABLE');
disp(serviceTable);

cases = [20 40 60];
baseSeed = 42;

avgWaitAll = nan(size(cases));
utilAll    = nan(size(cases));
servedAll  = zeros(size(cases));

for k = 1:numel(cases)
    nTarget = cases(k);
    rng(baseSeed + nTarget, 'twister');

    [rows, metrics] = runCase(nTarget, STORE_OPEN_MIN, STORE_CLOSE_MIN, IA_MIN, IA_MAX, serviceTimes, serviceProbs);

    avgWaitAll(k) = metrics.avg_waiting_time;
    utilAll(k)    = metrics.cashier_utilization;
    servedAll(k)  = metrics.customers_served;

    fprintf('\n========================================\n');
    fprintf('CASE TARGET: %d CUSTOMERS\n', nTarget);
    fprintf('CUSTOMERS ARRIVED BY CLOSE AND SERVED: %d\n', metrics.customers_served);
    fprintf('========================================\n');

    showN = min(10, size(rows,1));
    T = array2table(rows(1:showN, :), ...
        'VariableNames', {'ID','Interarrival','Arrival','ServiceStart','ServiceTime','Completion','Waiting','TimeInSystem'});
    disp(T);

    fprintf('--- PERFORMANCE METRICS ---\n');
    fprintf('Average waiting time: %.4f minutes\n', metrics.avg_waiting_time);
    fprintf('Average time in system: %.4f minutes\n', metrics.avg_time_in_system);
    fprintf('Probability of waiting: %.4f\n', metrics.probability_of_waiting);
    fprintf('Cashier utilization: %.4f\n', metrics.cashier_utilization);
    fprintf('Idle time percentage: %.4f\n', metrics.idle_time_percentage);
    fprintf('Simulation end time: %.2f minutes after opening\n', metrics.sim_end_time_min);
end

figure;
plot(cases, avgWaitAll, '-o', 'LineWidth', 2);
xlabel('# of customers (target)');
ylabel('Avg waiting time (min)');
title('Avg waiting time vs customer load');
grid on;
saveas(gcf, 'avg_wait_vs_customers.png');

figure;
plot(cases, utilAll, '-s', 'LineWidth', 2);
xlabel('# of customers (target)');
ylabel('Cashier utilization');
title('Cashier utilization vs customer load');
grid on;
ylim([0 1]);
saveas(gcf, 'utilization_vs_customers.png');

figure;
plot(cases, servedAll, '-d', 'LineWidth', 2);
xlabel('# of customers (target)');
ylabel('Customers served');
title('Customers served vs target');
grid on;
saveas(gcf, 'served_vs_target.png');

end

function [rows, metrics] = runCase(nTarget, STORE_OPEN_MIN, STORE_CLOSE_MIN, IA_MIN, IA_MAX, serviceTimes, serviceProbs)

rows = zeros(0, 8);

arrivalTime    = STORE_OPEN_MIN;
prevCompletion = STORE_OPEN_MIN;

totalBusy   = 0;
totalIdle   = 0;
waitedCount = 0;

for i = 1:nTarget
    interarrival = sampleUniformContinuous(IA_MIN, IA_MAX);
    nextArrival  = arrivalTime + interarrival;

    if nextArrival > STORE_CLOSE_MIN
        break;
    end

    arrivalTime = nextArrival;

    serviceTime  = sampleDiscrete(serviceTimes, serviceProbs);
    serviceStart = max(arrivalTime, prevCompletion);
    completion   = serviceStart + serviceTime;

    waiting = serviceStart - arrivalTime;
    if waiting > 0
        waitedCount = waitedCount + 1;
    end

    timeInSystem = completion - arrivalTime;

    idleGap   = max(0, arrivalTime - prevCompletion);
    totalIdle = totalIdle + idleGap;
    totalBusy = totalBusy + serviceTime;

    rows(end+1, :) = [i, interarrival, arrivalTime, serviceStart, serviceTime, completion, waiting, timeInSystem];
    prevCompletion = completion;
end

if isempty(rows)
    error('No customers arrived before closing under this random seed.');
end

simEnd = rows(end, 6);
totalWindow = simEnd - STORE_OPEN_MIN;

if totalWindow <= 0
    error('Invalid simulation window (totalWindow <= 0).');
end

nServed = size(rows, 1);

metrics = struct();
metrics.customers_served       = nServed;
metrics.avg_waiting_time       = mean(rows(:, 7));
metrics.avg_time_in_system     = mean(rows(:, 8));
metrics.probability_of_waiting = waitedCount / nServed;
metrics.cashier_utilization    = totalBusy / totalWindow;
metrics.idle_time_percentage   = totalIdle / totalWindow;
metrics.sim_end_time_min       = simEnd;

end

function x = sampleDiscrete(values, probs)
cdf = cumsum(probs);
r = rand();
idx = find(r <= cdf, 1, 'first');
x = values(idx);
end

function x = sampleUniformContinuous(a, b)
x = a + (b - a) * rand();
end
