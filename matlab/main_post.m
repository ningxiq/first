% ============================================================
%  大作业 1 — 后处理主脚本
%  - 读取 D:\FEM_HW1\out\Lxx 的算例
%  - 与欧拉-伯努利梁理论解对比 y=H/2 处挠度
%  - 输出位移/应变/应力云图
% ============================================================
clear; clc; close all;

base    = 'D:\FEM_HW1\out';
fig_dir = 'D:\FEM_HW1\report\figs';
if ~exist(fig_dir,'dir'); mkdir(fig_dir); end

H  = 6.5;       % mm
D  = 1.0;       % mm  (厚度)
E  = 110000;    % MPa
nu = 0.3;
q  = 1.0;       % N/mm  (单位长度上边线分布力)
I  = D * H^3 / 12;       % mm^4 (b=D, h=H)
G  = E / (2*(1+nu));
kappa = 5/6;             % 矩形截面 Timoshenko 剪切修正

L_list  = [6.5 15 30 60 100 143];
labels  = arrayfun(@(L) sprintf('L%g',L), L_list, 'UniformOutput', false);

% -------- 收集中性轴挠度 --------
fprintf('\n%-6s %-14s %-14s %-14s %-10s\n','L','uy_tip(FEM)','EB','Timoshenko','FEM/EB');
fprintf('%s\n', repmat('-',1,64));

T = struct();
for k = 1:numel(L_list)
    L = L_list(k);
    S = fem_read(fullfile(base, labels{k}));
    T(k).L = L;
    T(k).S = S;
    T(k).uy_tip = S.uy(end);     % 不依赖, 后面用 axis_uy 覆盖
    [~, idx_tip] = max(S.axis_x);
    T(k).uy_tip_axis = S.axis_uy(idx_tip);

    delta_EB    = -q*L^4/(8*E*I);             % 末端挠度 (向下为负)
    delta_TIMO  = delta_EB - q*L^2/(2*kappa*G*D*H);
    fprintf('%-6g %-14.6e %-14.6e %-14.6e %-10.4f\n', ...
        L, T(k).uy_tip_axis, delta_EB, delta_TIMO, T(k).uy_tip_axis/delta_EB);
end

% -------- 沿轴线对比 (只画几个有代表性的 L) --------
fig = figure('Position',[100 100 1100 700]);
plot_idx = [1 2 3 4 5 6];
ncol = 3; nrow = 2;
for kk = 1:numel(plot_idx)
    k = plot_idx(kk);
    S = T(k).S; L = T(k).L;
    x = S.axis_x;
    uy_fem = S.axis_uy;
    uy_eb  = -q*x.^2.*(6*L^2 - 4*L*x + x.^2) / (24*E*I);  % 悬臂梁挠度曲线
    subplot(nrow, ncol, kk);
    plot(x, uy_fem,'b-','LineWidth',1.5); hold on;
    plot(x, uy_eb, 'r--','LineWidth',1.2);
    xlabel('x [mm]'); ylabel('u_y [mm]');
    title(sprintf('L = %g mm', L));
    legend({'FEM (y=H/2)','Euler–Bernoulli'},'Location','SouthWest');
    grid on;
end
sgtitle('中性轴 y = H/2 位移：FEM vs Euler-Bernoulli');
saveas(fig, fullfile(fig_dir,'axis_compare.png'));
close(fig);

% -------- 末端挠度随 L 变化 (双对数 / 误差) --------
LL = arrayfun(@(s) s.L, T);
uF = arrayfun(@(s) s.uy_tip_axis, T);
uE = -q*LL.^4/(8*E*I);
uT = uE - q*LL.^2/(2*kappa*G*D*H);

fig = figure('Position',[100 100 900 360]);
subplot(1,2,1);
loglog(LL, abs(uF),'bo-','LineWidth',1.4,'MarkerSize',7); hold on;
loglog(LL, abs(uE),'r^--','LineWidth',1.2,'MarkerSize',7);
loglog(LL, abs(uT),'gs:','LineWidth',1.2,'MarkerSize',7);
xlabel('L [mm]'); ylabel('|u_{y,tip}| [mm]');
legend({'FEM','Euler–Bernoulli','Timoshenko'},'Location','SouthEast');
title('末端挠度 vs L'); grid on;

subplot(1,2,2);
semilogx(LL, (uF./uE - 1)*100,'bo-','LineWidth',1.4); hold on;
semilogx(LL, (uT./uE - 1)*100,'gs:','LineWidth',1.2);
xlabel('L [mm]'); ylabel('与 EB 的相对误差 [%]');
legend({'FEM','Timoshenko'},'Location','NorthEast');
title('相对 Euler-Bernoulli 的误差'); grid on;
saveas(fig, fullfile(fig_dir,'tip_vs_L.png'));
close(fig);

% -------- 云图 (每个 L 单独一组) --------
for k = 1:numel(L_list)
    plot_contours(T(k).S, labels{k}, fig_dir);
end

% -------- 收敛性 (L=60) --------
conv_dir = fullfile(base,'conv_L60');
if exist(conv_dir,'dir')
    sub = dir(conv_dir);
    sub = sub([sub.isdir] & ~ismember({sub.name},{'.','..'}));
    nx = []; ny = []; ut = [];
    for i = 1:numel(sub)
        Sc = fem_read(fullfile(conv_dir, sub(i).name));
        nx(end+1,1) = Sc.nx;
        ny(end+1,1) = Sc.ny;
        [~,idx] = max(Sc.axis_x);
        ut(end+1,1) = Sc.axis_uy(idx);
    end
    [~,ord] = sort(nx); nx = nx(ord); ny = ny(ord); ut = ut(ord);
    fig = figure('Position',[100 100 600 400]);
    plot(nx, abs(ut), 'bo-','LineWidth',1.5,'MarkerSize',7); hold on;
    yline(abs(-q*60^4/(8*E*I)), 'r--', 'EB');
    xlabel('网格细度 nx (ny 同步加密)');
    ylabel('|u_{y,tip}|  [mm]');
    title('L = 60 mm 网格收敛性');
    grid on;
    saveas(fig, fullfile(fig_dir,'convergence_L60.png'));
    close(fig);
    fprintf('\n收敛性数据已保存: %s\n', fullfile(fig_dir,'convergence_L60.png'));
end

fprintf('\n所有图保存到: %s\n', fig_dir);
