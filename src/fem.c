/*
 * 大作业 1 — 平面应力悬臂梁有限元分析
 * 3 节点常应变三角形单元（CST），平面应力
 *
 *   问题描述:
 *     左端固定 (x=0 全部自由度=0)
 *     上边界 y=H 受均布载荷 q 向下
 *     材料: E, nu, 厚度 D
 *     几何: 长 L, 高 H
 *
 *   命令行: fem.exe L H D E nu q nx ny outdir
 *
 *   输出 (outdir 下):
 *     nodes.dat       —— 节点位移
 *     elements.dat    —— 单元应变/应力
 *     axis.dat        —— 中性轴 (y=H/2) 位移
 *     meta.txt        —— 算例信息
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>

typedef struct { int i, j; double v; } Trip;

static int cmp_trip(const void *a, const void *b) {
    const Trip *x = (const Trip *)a;
    const Trip *y = (const Trip *)b;
    if (x->i != y->i) return (x->i < y->i) ? -1 : 1;
    if (x->j != y->j) return (x->j < y->j) ? -1 : 1;
    return 0;
}

/* ---- 三角形单元刚度矩阵 (6x6, 平面应力) ---- */
static void cst_ke(double x1, double y1, double x2, double y2,
                   double x3, double y3,
                   double E, double nu, double t,
                   double Ke[6][6], double B[3][6], double *area)
{
    double b1 = y2 - y3, b2 = y3 - y1, b3 = y1 - y2;
    double c1 = x3 - x2, c2 = x1 - x3, c3 = x2 - x1;
    double A2 = x1*(y2 - y3) + x2*(y3 - y1) + x3*(y1 - y2); /* 2A (有向) */
    double A  = 0.5 * fabs(A2);
    *area = A;
    double inv2A = 1.0 / A2;     /* 保留有向, 不影响 K = B^T D B A */

    /* B (3x6) */
    double Bb[3][6] = {
        { b1*inv2A, 0,        b2*inv2A, 0,        b3*inv2A, 0        },
        { 0,        c1*inv2A, 0,        c2*inv2A, 0,        c3*inv2A },
        { c1*inv2A, b1*inv2A, c2*inv2A, b2*inv2A, c3*inv2A, b3*inv2A }
    };
    memcpy(B, Bb, sizeof(Bb));

    /* 平面应力本构 D (3x3) */
    double f = E / (1.0 - nu*nu);
    double D[3][3] = {
        { f,       f*nu,    0           },
        { f*nu,    f,       0           },
        { 0,       0,       f*(1-nu)/2  }
    };

    /* DB = D * B   (3x6) */
    double DB[3][6];
    for (int i = 0; i < 3; i++)
        for (int j = 0; j < 6; j++) {
            double s = 0;
            for (int k = 0; k < 3; k++) s += D[i][k] * Bb[k][j];
            DB[i][j] = s;
        }

    /* Ke = B^T * DB * A * t  (6x6) */
    for (int i = 0; i < 6; i++)
        for (int j = 0; j < 6; j++) {
            double s = 0;
            for (int k = 0; k < 3; k++) s += Bb[k][i] * DB[k][j];
            Ke[i][j] = s * A * t;
        }
}

/* ---- 三元组 -> CSR (合并重复) ---- */
static void build_csr(Trip *T, int nt, int N,
                      int **rp_out, int **ci_out, double **va_out, int *nnz_out)
{
    qsort(T, nt, sizeof(Trip), cmp_trip);
    int *rp = (int *)calloc(N + 1, sizeof(int));
    int *ci_buf = (int *)malloc(nt * sizeof(int));
    double *va_buf = (double *)malloc(nt * sizeof(double));
    int nnz = 0;
    int k = 0;
    while (k < nt) {
        int kk = k;
        double s = 0;
        while (kk < nt && T[kk].i == T[k].i && T[kk].j == T[k].j) { s += T[kk].v; kk++; }
        ci_buf[nnz] = T[k].j;
        va_buf[nnz] = s;
        rp[T[k].i + 1]++;
        nnz++;
        k = kk;
    }
    for (int i = 0; i < N; i++) rp[i + 1] += rp[i];
    int *ci = (int *)malloc(nnz * sizeof(int));
    double *va = (double *)malloc(nnz * sizeof(double));
    memcpy(ci, ci_buf, nnz * sizeof(int));
    memcpy(va, va_buf, nnz * sizeof(double));
    free(ci_buf); free(va_buf);
    *rp_out = rp; *ci_out = ci; *va_out = va; *nnz_out = nnz;
}

/* ---- CG + Jacobi 预处理 ---- */
static int cg_solve(int N, int *rp, int *ci, double *va,
                    double *b, double *x, double tol, int maxit)
{
    double *r = (double *)calloc(N, sizeof(double));
    double *z = (double *)calloc(N, sizeof(double));
    double *p = (double *)calloc(N, sizeof(double));
    double *Ap = (double *)calloc(N, sizeof(double));
    double *invD = (double *)calloc(N, sizeof(double));

    for (int i = 0; i < N; i++) {
        double d = 0;
        for (int k = rp[i]; k < rp[i + 1]; k++) if (ci[k] == i) { d = va[k]; break; }
        invD[i] = (d != 0) ? 1.0 / d : 1.0;
    }

    for (int i = 0; i < N; i++) {
        x[i] = 0;
        r[i] = b[i];
        z[i] = invD[i] * r[i];
        p[i] = z[i];
    }
    double rz = 0;
    for (int i = 0; i < N; i++) rz += r[i] * z[i];
    double bnorm = 0;
    for (int i = 0; i < N; i++) bnorm += b[i] * b[i];
    bnorm = sqrt(bnorm);
    if (bnorm < 1e-30) bnorm = 1.0;

    int it;
    for (it = 0; it < maxit; it++) {
        for (int i = 0; i < N; i++) {
            double s = 0;
            for (int k = rp[i]; k < rp[i + 1]; k++) s += va[k] * p[ci[k]];
            Ap[i] = s;
        }
        double pAp = 0;
        for (int i = 0; i < N; i++) pAp += p[i] * Ap[i];
        if (fabs(pAp) < 1e-300) break;
        double alpha = rz / pAp;
        for (int i = 0; i < N; i++) { x[i] += alpha * p[i]; r[i] -= alpha * Ap[i]; }
        double rn = 0;
        for (int i = 0; i < N; i++) rn += r[i] * r[i];
        rn = sqrt(rn);
        if (rn / bnorm < tol) { it++; break; }
        for (int i = 0; i < N; i++) z[i] = invD[i] * r[i];
        double rz_new = 0;
        for (int i = 0; i < N; i++) rz_new += r[i] * z[i];
        double beta = rz_new / rz;
        for (int i = 0; i < N; i++) p[i] = z[i] + beta * p[i];
        rz = rz_new;
    }
    free(r); free(z); free(p); free(Ap); free(invD);
    return it;
}

/* ---- 主程序 ---- */
int main(int argc, char **argv)
{
    if (argc < 10) {
        fprintf(stderr,
            "用法: %s L H D E nu q nx ny outdir\n"
            "  L,H,D 单位 mm; E 单位 MPa; q 单位 N/mm (向下作用于上边界)\n",
            argv[0]);
        return 1;
    }
    double L  = atof(argv[1]);
    double H  = atof(argv[2]);
    double D  = atof(argv[3]);
    double E  = atof(argv[4]);
    double nu = atof(argv[5]);
    double q  = atof(argv[6]);
    int nx    = atoi(argv[7]);
    int ny    = atoi(argv[8]);
    const char *outdir = argv[9];

    if (nx < 1 || ny < 1) { fprintf(stderr, "nx, ny 必须 >= 1\n"); return 1; }
    if (ny % 2 != 0) {
        fprintf(stderr, "提示: ny 设为偶数, 使 y=H/2 落在节点上 (现 ny=%d)\n", ny);
    }

    int nnode = (nx + 1) * (ny + 1);
    int nelem = nx * ny * 2;
    int ndof  = 2 * nnode;

    /* ---- 节点 ---- */
    double *X = (double *)malloc(nnode * sizeof(double));
    double *Y = (double *)malloc(nnode * sizeof(double));
    for (int j = 0; j <= ny; j++)
        for (int i = 0; i <= nx; i++) {
            int n = j * (nx + 1) + i;
            X[n] = (double)i * L / nx;
            Y[n] = (double)j * H / ny;
        }

    /* ---- 单元 (每矩形 2 个三角形) ---- */
    int *EL = (int *)malloc(nelem * 3 * sizeof(int));
    int e = 0;
    for (int j = 0; j < ny; j++)
        for (int i = 0; i < nx; i++) {
            int n0 = j * (nx + 1) + i;
            int n1 = n0 + 1;
            int n2 = n0 + (nx + 1);
            int n3 = n2 + 1;
            /* 第一个三角: n0, n1, n3 */
            EL[3*e+0] = n0; EL[3*e+1] = n1; EL[3*e+2] = n3; e++;
            /* 第二个三角: n0, n3, n2 */
            EL[3*e+0] = n0; EL[3*e+1] = n3; EL[3*e+2] = n2; e++;
        }

    /* ---- 装配总刚 (三元组) ---- */
    int trip_cap = nelem * 36 + 2 * (ny + 1) + 16;
    Trip *T = (Trip *)malloc(trip_cap * sizeof(Trip));
    int nt = 0;
    double *F = (double *)calloc(ndof, sizeof(double));

    /* 单元装配 */
    for (int el = 0; el < nelem; el++) {
        int n[3] = { EL[3*el], EL[3*el+1], EL[3*el+2] };
        double Ke[6][6], B[3][6], A;
        cst_ke(X[n[0]], Y[n[0]], X[n[1]], Y[n[1]], X[n[2]], Y[n[2]],
               E, nu, D, Ke, B, &A);
        int dof[6] = { 2*n[0], 2*n[0]+1, 2*n[1], 2*n[1]+1, 2*n[2], 2*n[2]+1 };
        for (int a = 0; a < 6; a++)
            for (int b = 0; b < 6; b++) {
                T[nt].i = dof[a]; T[nt].j = dof[b]; T[nt].v = Ke[a][b]; nt++;
            }
    }

    /* ---- 上边界载荷: y = H 节点, 力 = -q * dx_avg, 顶点端点取一半 ---- */
    {
        int j = ny;
        double dx = L / nx;
        for (int i = 0; i <= nx; i++) {
            int n = j * (nx + 1) + i;
            double w = dx;
            if (i == 0 || i == nx) w = dx / 2.0;
            F[2*n + 1] += -q * w;     /* y 方向向下 */
        }
    }

    /* ---- 边界条件: x=0 全部固定. 用大数罚因子. ---- */
    /* 估计对角最大值 */
    double diag_max = 0;
    for (int k = 0; k < nt; k++) if (T[k].i == T[k].j && T[k].v > diag_max) diag_max = T[k].v;
    double penalty = diag_max * 1e10;
    {
        int i = 0;
        for (int j = 0; j <= ny; j++) {
            int n = j * (nx + 1) + i;
            T[nt].i = 2*n;   T[nt].j = 2*n;   T[nt].v = penalty; nt++;
            T[nt].i = 2*n+1; T[nt].j = 2*n+1; T[nt].v = penalty; nt++;
            F[2*n]   = 0;
            F[2*n+1] = 0;
        }
    }

    /* ---- 装配 CSR ---- */
    int *rp, *ci, nnz;
    double *va;
    build_csr(T, nt, ndof, &rp, &ci, &va, &nnz);
    free(T);

    /* ---- 求解 ---- */
    double *u = (double *)calloc(ndof, sizeof(double));
    int it = cg_solve(ndof, rp, ci, va, F, u, 1e-10, 50000);
    fprintf(stderr, "[fem] L=%.3f nx=%d ny=%d ndof=%d nnz=%d CG_iter=%d\n",
            L, nx, ny, ndof, nnz, it);

    /* ---- 计算单元应变/应力 ---- */
    double *eps = (double *)calloc(nelem * 3, sizeof(double));
    double *sig = (double *)calloc(nelem * 3, sizeof(double));
    double f = E / (1.0 - nu*nu);
    for (int el = 0; el < nelem; el++) {
        int n[3] = { EL[3*el], EL[3*el+1], EL[3*el+2] };
        double Ke[6][6], B[3][6], A;
        cst_ke(X[n[0]], Y[n[0]], X[n[1]], Y[n[1]], X[n[2]], Y[n[2]],
               E, nu, D, Ke, B, &A);
        double ue[6] = {
            u[2*n[0]], u[2*n[0]+1],
            u[2*n[1]], u[2*n[1]+1],
            u[2*n[2]], u[2*n[2]+1]
        };
        double e_xx = 0, e_yy = 0, g_xy = 0;
        for (int k = 0; k < 6; k++) {
            e_xx += B[0][k] * ue[k];
            e_yy += B[1][k] * ue[k];
            g_xy += B[2][k] * ue[k];
        }
        eps[3*el+0] = e_xx; eps[3*el+1] = e_yy; eps[3*el+2] = g_xy;
        sig[3*el+0] = f * (e_xx + nu * e_yy);
        sig[3*el+1] = f * (nu * e_xx + e_yy);
        sig[3*el+2] = f * (1.0 - nu) / 2.0 * g_xy;
    }

    /* ---- 输出 ---- */
    char path[1024];

    snprintf(path, sizeof(path), "%s/nodes.dat", outdir);
    FILE *fp = fopen(path, "w");
    fprintf(fp, "# nid x[mm] y[mm] ux[mm] uy[mm]\n");
    for (int n = 0; n < nnode; n++)
        fprintf(fp, "%d %.10e %.10e %.10e %.10e\n", n, X[n], Y[n], u[2*n], u[2*n+1]);
    fclose(fp);

    snprintf(path, sizeof(path), "%s/elements.dat", outdir);
    fp = fopen(path, "w");
    fprintf(fp, "# eid n1 n2 n3 eps_xx eps_yy gam_xy sig_xx sig_yy tau_xy\n");
    for (int el = 0; el < nelem; el++)
        fprintf(fp, "%d %d %d %d %.10e %.10e %.10e %.10e %.10e %.10e\n",
                el, EL[3*el], EL[3*el+1], EL[3*el+2],
                eps[3*el], eps[3*el+1], eps[3*el+2],
                sig[3*el], sig[3*el+1], sig[3*el+2]);
    fclose(fp);

    /* y=H/2 轴线节点 (要求 ny 为偶数) */
    snprintf(path, sizeof(path), "%s/axis.dat", outdir);
    fp = fopen(path, "w");
    fprintf(fp, "# x[mm] ux[mm] uy[mm]\n");
    int j_mid = ny / 2;
    for (int i = 0; i <= nx; i++) {
        int n = j_mid * (nx + 1) + i;
        fprintf(fp, "%.10e %.10e %.10e\n", X[n], u[2*n], u[2*n+1]);
    }
    fclose(fp);

    snprintf(path, sizeof(path), "%s/meta.txt", outdir);
    fp = fopen(path, "w");
    fprintf(fp, "L %.10e\nH %.10e\nD %.10e\nE %.10e\nnu %.10e\nq %.10e\nnx %d\nny %d\nnnode %d\nnelem %d\n",
            L, H, D, E, nu, q, nx, ny, nnode, nelem);
    /* 最大节点位移幅值 (用于收敛判定) */
    double umax = 0;
    for (int n = 0; n < nnode; n++) {
        double ux = u[2*n], uy = u[2*n+1];
        double m = sqrt(ux*ux + uy*uy);
        if (m > umax) umax = m;
    }
    fprintf(fp, "umax %.10e\n", umax);
    /* 自由端中性轴挠度 */
    {
        int n = j_mid * (nx + 1) + nx;
        fprintf(fp, "uy_tip %.10e\n", u[2*n+1]);
    }
    fclose(fp);

    free(X); free(Y); free(EL); free(F); free(u); free(eps); free(sig);
    free(rp); free(ci); free(va);
    return 0;
}
