# build_docx.ps1 — 用 Word COM 生成大作业 1 报告
# 输出: D:\FEM_HW1\report\大作业1_报告.docx
# 注: 该脚本运行需要本机已安装 Microsoft Word。

$ErrorActionPreference = 'Stop'

$figDir = 'D:\FEM_HW1\report\figs'
$docPath = 'D:\FEM_HW1\report\大作业1_报告.docx'

if (Test-Path $docPath) { Remove-Item $docPath -Force }

$word = New-Object -ComObject Word.Application
$word.Visible = $false
$word.DisplayAlerts = 0   # wdAlertsNone

try {
    $doc = $word.Documents.Add()

    # 默认中文字体
    $doc.Content.Font.Name      = 'Times New Roman'
    $doc.Content.Font.NameFarEast = '宋体'
    $doc.Content.Font.Size      = 11

    $sel = $word.Selection

    function Add-Heading([string]$text, [int]$level) {
        # wdStyleHeading1 = -2, Heading2 = -3, Heading3 = -4
        $styleIdx = -1 - $level
        $sel.Style = $styleIdx
        $sel.TypeText($text)
        $sel.TypeParagraph()
    }
    function Add-Para([string]$text) {
        $sel.Style = -1   # wdStyleNormal
        if ($text) { $sel.TypeText($text) }
        $sel.TypeParagraph()
    }
    function Add-Image([string]$path, [single]$widthPt = 460) {
        if (-not (Test-Path $path)) { return }
        $sel.Style = -1
        $sel.ParagraphFormat.Alignment = 1
        $shp = $sel.InlineShapes.AddPicture($path, $false, $true)
        $shp.LockAspectRatio = -1
        $shp.Width = $widthPt
        $sel.TypeParagraph()
        $sel.ParagraphFormat.Alignment = 0
    }
    function Add-Caption([string]$text) {
        $sel.Style = -1
        $sel.ParagraphFormat.Alignment = 1
        $sel.Font.Italic = -1
        $sel.Font.Size = 10
        $sel.TypeText($text)
        $sel.Font.Italic = 0
        $sel.Font.Size = 11
        $sel.TypeParagraph()
        $sel.ParagraphFormat.Alignment = 0
    }
    # 简单 2D 数组建表 (含表头, 第 1 行加粗)
    function Add-Table([object[][]]$rows) {
        $nr = $rows.Count
        $nc = $rows[0].Count
        $rng = $sel.Range
        $tbl = $doc.Tables.Add($rng, $nr, $nc)
        $tbl.Borders.Enable = $true
        for ($i = 0; $i -lt $nr; $i++) {
            for ($j = 0; $j -lt $nc; $j++) {
                $cell = $tbl.Cell($i+1, $j+1)
                $cell.Range.Text = [string]$rows[$i][$j]
                if ($i -eq 0) { $cell.Range.Font.Bold = -1 }
            }
        }
        # 把光标移到表后, 再换段
        $word.Selection.EndKey(6) | Out-Null   # wdStory = 6
        $sel.TypeParagraph()
    }

    # ========== 标题 ==========
    $sel.ParagraphFormat.Alignment = 1
    $sel.Font.Size = 18
    $sel.Font.Bold = -1
    $sel.TypeText('大作业 1 — 平面应力悬臂梁有限元分析报告')
    $sel.TypeParagraph()
    $sel.Font.Bold = 0
    $sel.Font.Size = 11
    $sel.TypeText('同济大学航力学院  指导教师: 刘宁  2026 春季')
    $sel.TypeParagraph()
    $sel.TypeText('作者: ____________   班级: ____________   学号: ____________')
    $sel.TypeParagraph()
    $sel.ParagraphFormat.Alignment = 0
    $sel.TypeParagraph()

    # ========== 1. 问题描述 ==========
    Add-Heading '1. 问题描述' 1
    Add-Para '平面应力悬臂梁,左端 (x = 0) 全部位移自由度被约束,上边线 (y = H) 受向下的均布线载荷 q。'
    Add-Table @(
        @('参数', '数值'),
        @('长度 L', '6.5 ~ 143 mm (变量)'),
        @('高度 H', '6.5 mm'),
        @('厚度 D', '1 mm'),
        @('弹性模量 E', '110 000 MPa'),
        @('泊松比 ν', '0.3'),
        @('均布线载荷 q', '1 N/mm')
    )

    # ========== 2. 有限元方法 ==========
    Add-Heading '2. 有限元方法' 1

    Add-Heading '2.1 网格与单元' 2
    Add-Para '单元类型:3 节点常应变三角形 (CST)。把矩形域沿 x 划成 nx 段、沿 y 划成 ny 段,每个矩形对角分裂为 2 个三角,节点数 (nx+1)(ny+1),单元数 2·nx·ny。ny 取偶数,使中性轴 y = H/2 落在节点行上,便于直接读取。'

    Add-Heading '2.2 单元刚度矩阵' 2
    Add-Para '平面应力本构 D = E/(1−ν²) · [[1, ν, 0],[ν, 1, 0],[0, 0, (1−ν)/2]]。CST 应变-位移矩阵 B 在单元内为常数,单元刚度 Kᵉ = BᵀDB · A · t,t = D 为厚度。'

    Add-Heading '2.3 总刚组装' 2
    Add-Para '用三元组 (i, j, v) 缓存所有单元贡献,排序后合并重复条目转 CSR 格式 (build_csr)。约束 (x = 0 节点的两个自由度) 使用罚函数法:对应对角元加上 1e10 × diag_max,对应外力项设为 0。'

    Add-Heading '2.4 线性方程组求解' 2
    Add-Para '采用共轭梯度 (CG) + Jacobi 预处理,相对残差容差 1e-10,最大 50000 次迭代。CG 利用了刚度矩阵的对称正定性,与 CSR 配合内存开销极小。'

    Add-Heading '2.5 应变与应力恢复' 2
    Add-Para '每个单元在装配时缓存 B 矩阵,求解后令 ε = B uᵉ,σ = D ε (CST 单元内为常值)。'

    Add-Heading '2.6 程序结构' 2
    Add-Para '源文件:src/fem.c (单文件,约 360 行,仅依赖 C 标准库)。'
    Add-Para '调用接口:fem.exe  L  H  D  E  nu  q  nx  ny  outdir'
    Add-Para '输出文件 (在 outdir 下):'
    Add-Table @(
        @('文件', '内容'),
        @('nodes.dat',    '节点编号、坐标、位移 (ux, uy)'),
        @('elements.dat', '单元拓扑、应变 (εxx, εyy, γxy)、应力 (σxx, σyy, τxy)'),
        @('axis.dat',     '中性轴 y = H/2 上的位移'),
        @('meta.txt',     '算例元数据 (含最大节点位移 umax、自由端挠度 uy_tip)')
    )

    # ========== 3. 网格收敛性 ==========
    Add-Heading '3. 网格收敛性' 1
    Add-Para '固定 L = 60 mm,逐次细化网格:'
    Add-Table @(
        @('nx × ny', '节点数', 'uy_tip [mm]'),
        @('24 × 4',   '125',  '-0.4943'),
        @('48 × 8',   '441',  '-0.6022'),
        @('96 × 12',  '1261', '-0.6331'),
        @('144 × 18', '2755', '-0.6426'),
        @('192 × 24', '4825', '-0.6460')
    )
    Add-Para '最末两网格相对差 < 0.6%,已收敛。所有 L 算例均使用 ny = 12,nx 按 ny · L / H 取整以保持单元近似正方。'
    Add-Image (Join-Path $figDir 'convergence_L60.png')
    Add-Caption '图 1 — L = 60 mm 网格收敛性'

    # ========== 4. L 变化下的轴线挠度对比 ==========
    Add-Heading '4. L 变化下的轴线挠度对比' 1
    Add-Para '中性轴 (y = H/2) 处的 FEM 自由端挠度与梁理论解对比:'
    Add-Para '  Euler-Bernoulli:  δ_EB    = qL⁴ / (8EI),     I = DH³/12'
    Add-Para '  Timoshenko    :  δ_Tim  = δ_EB + qL² / (2κGA),  κ = 5/6 (矩形截面)'
    Add-Table @(
        @('L [mm]', 'uy_tip(FEM)', 'δ_EB',        'δ_Timoshenko', 'FEM/EB'),
        @('6.5',    '-1.747e-4',   '-8.864e-5',   '-1.808e-4',    '1.971'),
        @('15',     '-2.927e-3',   '-2.514e-3',   '-3.005e-3',    '1.165'),
        @('30',     '-4.100e-2',   '-4.022e-2',   '-4.218e-2',    '1.019'),
        @('60',     '-6.331e-1',   '-6.435e-1',   '-6.514e-1',    '0.984'),
        @('100',    '-4.850',      '-4.965',      '-4.987',       '0.977'),
        @('143',    '-20.227',     '-20.764',     '-20.808',      '0.974')
    )
    Add-Image (Join-Path $figDir 'axis_compare.png')
    Add-Caption '图 2 — 中性轴 y = H/2 位移:FEM vs Euler-Bernoulli'
    Add-Image (Join-Path $figDir 'tip_vs_L.png')
    Add-Caption '图 3 — 末端挠度随 L 的变化与相对误差'

    Add-Heading '4.1 差距来源分析' 2
    Add-Para '(1) 剪切变形:Euler-Bernoulli 梁忽略了横截面上的剪切变形,假定截面变形后仍垂直于中性轴。当 L/H 较小 (梁较短粗) 时,剪切贡献相对弯曲贡献不可忽略,体现为 FEM 解远大于 EB 解。Timoshenko 梁理论加入剪切修正后与 FEM 解明显接近——L = 6.5 mm 时 FEM/Timoshenko ≈ 0.97,证实剪切是主导误差源。'
    Add-Para '(2) EB 假设的固支端约束方式不同:EB 假设固支端横截面刚性平移与转动均为零;FEM 中 x = 0 上所有节点位移为零相当于约束了整个端面,会"过约束"端部附近,使 FEM 解略偏小 (在长梁的极限下 FEM 比 EB 小 ~2.6%)。'
    Add-Para '(3) 泊松效应:平面应力下 σxx 引起 εyy 收缩,y 方向亦产生位移,该效应被纯梁理论忽略。'
    Add-Para '(4) CST 单元的"剪切自锁"在弯曲主导问题下也会引入正向偏差,但在足够细化的网格下被抑制 (见第 3 节)。'

    # ========== 5. 云图 ==========
    Add-Heading '5. 云图 (位移 / 应变 / 应力)' 1
    Add-Para '每个 L 算例生成 9 张云图 (节点位移 ux / uy / |u|,单元应变 εxx / εyy / γxy,单元应力 σxx / σyy / τxy)。下面按 L 顺序依次给出。'

    $L_list = @('6.5','15','30','60','100','143')
    $fields = @(
        @{key='ux';     cap='u_x [mm]'},
        @{key='uy';     cap='u_y [mm]'},
        @{key='umag';   cap='|u| [mm]'},
        @{key='eps_xx'; cap='ε_xx'},
        @{key='eps_yy'; cap='ε_yy'},
        @{key='gam_xy'; cap='γ_xy'},
        @{key='sig_xx'; cap='σ_xx [MPa]'},
        @{key='sig_yy'; cap='σ_yy [MPa]'},
        @{key='tau_xy'; cap='τ_xy [MPa]'}
    )
    $figIdx = 4
    foreach ($L in $L_list) {
        Add-Heading ("5.{0} L = {1} mm" -f ([Array]::IndexOf($L_list,$L)+1), $L) 2
        foreach ($f in $fields) {
            $p = Join-Path $figDir ("L{0}_{1}.png" -f $L, $f.key)
            if (Test-Path $p) {
                Add-Image $p 420
                Add-Caption ("图 {0} — L = {1} mm,{2}" -f $figIdx, $L, $f.cap)
                $figIdx++
            }
        }
    }

    Add-Heading '5.X 剪应变 / 剪应力分析 (与问题 2 联动)' 2
    Add-Para '· τ_xy 在中性轴 y = H/2 处达到最大,沿厚度方向呈"抛物线"分布——这是平面问题精确解的特征。'
    Add-Para '· 剪应力沿 x 方向几乎为常数 (等于剪力 V = q(L−x) 除以截面),靠近固定端略有应力集中。'
    Add-Para '· γ_xy 与 τ_xy 同分布 (线性本构 τ = G γ)。'
    Add-Para '· 梁理论假设截面平面变形后保持平面 → γ_xy = 0,与 FEM 结果直接矛盾。这正是第 4 节中 EB 解低估了挠度的物理原因。'
    Add-Para '· 在 L 较小时,剪应力分布与端部加载边界距离短,自由端附近出现明显的局部干扰 (圣维南效应),梁理论无法捕捉,这进一步放大了 EB 解与 FEM 解的差距。'

    # ========== 6. 结论 ==========
    Add-Heading '6. 结论' 1
    Add-Para '(1) C 语言实现的 CST 三角形单元有限元程序通过了网格收敛性验证。'
    Add-Para '(2) 当梁的长高比 L/H ≥ 5 时,FEM 解与 Euler-Bernoulli 梁理论解相对误差 < 5%;当 L/H ≤ 1 时误差 ≈ 100%,必须使用 Timoshenko 梁理论或二维有限元。'
    Add-Para '(3) 剪切变形 (被 EB 忽略) 是主要误差源;σ_xx 沿截面接近线性、τ_xy 沿截面抛物线分布,与弹性力学精确解一致。'
    Add-Para '(4) 程序的稀疏 CSR + CG-Jacobi 求解器在 L = 143 mm、ndof ≈ 5746 的规模下数秒完成,适合在 5–7 个 L 值上进行参数研究。'

    # ========== 附录 ==========
    Add-Heading '附录 A — 文件清单' 1
    Add-Para 'D:\FEM_HW1\'
    Add-Para '├── src\fem.c                       — C 源文件'
    Add-Para '├── build\fem.exe                   — Windows x64 可执行 (MSVC /O2)'
    Add-Para '├── matlab\'
    Add-Para '│   ├── fem_read.m                  — 读取 fem.exe 输出'
    Add-Para '│   ├── plot_contours.m             — 云图绘制'
    Add-Para '│   └── main_post.m                 — 后处理主脚本'
    Add-Para '├── out\'
    Add-Para '│   ├── L6.5\, L15\, L30\, L60\, L100\, L143\'
    Add-Para '│   │   └── nodes.dat / elements.dat / axis.dat / meta.txt'
    Add-Para '│   └── conv_L60\                   — 收敛性数据'
    Add-Para '└── report\'
    Add-Para '    ├── 大作业1_报告.docx            — 本报告'
    Add-Para '    └── figs\                       — 56 张 PNG 图'

    Add-Heading '附录 B — 编译与运行步骤' 1
    Add-Para '编译 (MSVC, x64):'
    Add-Para '"D:\Program Files\Microsoft Visual Studio\2022\Enterprise\VC\Auxiliary\Build\vcvarsall.bat" x64'
    Add-Para 'cl /nologo /O2 /D_CRT_SECURE_NO_WARNINGS /Fe:D:\FEM_HW1\build\fem.exe D:\FEM_HW1\src\fem.c'
    Add-Para '运行 (示例: L = 60 mm):'
    Add-Para 'D:\FEM_HW1\build\fem.exe 60 6.5 1 110000 0.3 1 96 12 D:\FEM_HW1\out\L60'
    Add-Para '后处理 (MATLAB R2026a):'
    Add-Para 'matlab -batch "cd ''D:\FEM_HW1\matlab''; main_post"'

    Add-Heading '附录 C — 调试通过截图' 1
    Add-Para '(此处粘贴 PowerShell 编译截图与单算例运行截图。已为占位符,提交前请补全。)'

    $doc.SaveAs([ref]$docPath, [ref]16)   # wdFormatXMLDocument = 16 (.docx)
    $doc.Close()
    Write-Output "已生成: $docPath"
}
finally {
    $word.Quit()
    [System.Runtime.Interopservices.Marshal]::ReleaseComObject($word) | Out-Null
}
