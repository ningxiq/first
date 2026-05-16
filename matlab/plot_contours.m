function plot_contours(S, label, outdir)
% 绘制位移/应变/应力云图
% 节点量用 trisurf; 单元量用 patch (常应变三角形, 单元常值)
if ~exist(outdir,'dir'); mkdir(outdir); end

% --- 节点位移 (x, y, magnitude) ---
fields_node = { ...
    'ux', S.ux,                                  'u_x [mm]'; ...
    'uy', S.uy,                                  'u_y [mm]'; ...
    'umag', sqrt(S.ux.^2 + S.uy.^2),             '|u| [mm]'  ...
};
for i = 1:size(fields_node,1)
    fig = figure('Visible','off','Position',[100 100 900 280]);
    trisurf(S.tri, S.x, S.y, fields_node{i,2}, ...
            'EdgeColor','none','FaceColor','interp');
    view(2); axis equal tight; colorbar; colormap('jet');
    title(sprintf('%s — %s', label, fields_node{i,3}));
    xlabel('x [mm]'); ylabel('y [mm]');
    saveas(fig, fullfile(outdir, sprintf('%s_%s.png', label, fields_node{i,1})));
    close(fig);
end

% --- 单元应变/应力 (常值, 用 patch 填色) ---
fields_el = { ...
    'eps_xx', S.eps_xx, '\epsilon_{xx}';
    'eps_yy', S.eps_yy, '\epsilon_{yy}';
    'gam_xy', S.gam_xy, '\gamma_{xy}';
    'sig_xx', S.sig_xx, '\sigma_{xx} [MPa]';
    'sig_yy', S.sig_yy, '\sigma_{yy} [MPa]';
    'tau_xy', S.tau_xy, '\tau_{xy} [MPa]'  ...
};
for i = 1:size(fields_el,1)
    fig = figure('Visible','off','Position',[100 100 900 280]);
    patch('Faces', S.tri, 'Vertices', [S.x S.y], ...
          'FaceVertexCData', fields_el{i,2}, ...
          'FaceColor','flat','EdgeColor','none');
    axis equal tight; colorbar; colormap('jet');
    title(sprintf('%s — %s', label, fields_el{i,3}));
    xlabel('x [mm]'); ylabel('y [mm]');
    saveas(fig, fullfile(outdir, sprintf('%s_%s.png', label, fields_el{i,1})));
    close(fig);
end
end
