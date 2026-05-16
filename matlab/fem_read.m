function S = fem_read(case_dir)
% 读取 fem.exe 输出
fid = fopen(fullfile(case_dir,'meta.txt'),'r');
S = struct();
while ~feof(fid)
    ln = fgetl(fid);
    if ~ischar(ln) || isempty(ln); continue; end
    tok = strsplit(strtrim(ln));
    key = tok{1}; val = str2double(tok{2});
    S.(key) = val;
end
fclose(fid);

N = dlmread(fullfile(case_dir,'nodes.dat'),'',1,0);
S.nid = N(:,1); S.x = N(:,2); S.y = N(:,3);
S.ux = N(:,4);  S.uy = N(:,5);

E = dlmread(fullfile(case_dir,'elements.dat'),'',1,0);
S.tri    = E(:,2:4) + 1;            % 1-based 节点编号
S.eps_xx = E(:,5);
S.eps_yy = E(:,6);
S.gam_xy = E(:,7);
S.sig_xx = E(:,8);
S.sig_yy = E(:,9);
S.tau_xy = E(:,10);

A = dlmread(fullfile(case_dir,'axis.dat'),'',1,0);
S.axis_x  = A(:,1);
S.axis_ux = A(:,2);
S.axis_uy = A(:,3);
end
