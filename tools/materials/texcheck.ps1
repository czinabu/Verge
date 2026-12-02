# Checks the exported gear finishes (value ranges, tiling seams, chip coverage) and builds a preview sheet.
# Reads <Dir>\<finish>\Color.png, NormalGL.png and ORM.png for plate, fabric, webbing, rubber, gunmetal, polymer, carpaint and rustpaint.
# Usage: pwsh -File tools\materials\texcheck.ps1 [-Dir assets\textures\gear] [-Preview <png>] [-NoPreview]
param(
    [string]$Dir = (Join-Path $PSScriptRoot '..\..\assets\textures\gear'),
    [string]$Preview = (Join-Path ([IO.Path]::GetTempPath()) 'ares_gear_preview.png'),
    [switch]$NoPreview
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
if (-not ('AresTex' -as [type])) {
$refs = @('System.Drawing', 'System.Drawing.Primitives', 'System.Drawing.Common', 'System.Private.Windows.GdiPlus', 'System.Private.Windows.Core') |
    Where-Object { try { [void][Reflection.Assembly]::Load($_); $true } catch { $false } }
Add-Type -ReferencedAssemblies $refs -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Collections.Generic;

public class AresImg {
    public int W, H;
    public float[] R, G, B; // 0..1
    public static AresImg Load(string path) {
        using (var bmp = new Bitmap(path)) {
            var img = new AresImg(); img.W = bmp.Width; img.H = bmp.Height;
            var d = bmp.LockBits(new Rectangle(0, 0, img.W, img.H), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            var buf = new byte[d.Stride * img.H];
            Marshal.Copy(d.Scan0, buf, 0, buf.Length);
            bmp.UnlockBits(d);
            int n = img.W * img.H; img.R = new float[n]; img.G = new float[n]; img.B = new float[n];
            for (int y = 0; y < img.H; y++) for (int x = 0; x < img.W; x++) {
                int o = y * d.Stride + x * 4, i = y * img.W + x;
                img.B[i] = buf[o] / 255f; img.G[i] = buf[o + 1] / 255f; img.R[i] = buf[o + 2] / 255f;
            }
            return img;
        }
    }
    public float[] Ch(char c) { return c == 'R' ? R : c == 'G' ? G : B; }
}

public static class AresTex {
    public static string Stats(float[] v) {
        var s = (float[])v.Clone(); Array.Sort(s);
        double sum = 0; foreach (var f in s) sum += f;
        Func<double, float> pc = p => s[(int)Math.Min(s.Length - 1, p * s.Length)];
        return String.Format("mean {0:F3}  p1 {1:F3}  p50 {2:F3}  p99 {3:F3}  min {4:F3}  max {5:F3}",
            sum / s.Length, pc(0.01), pc(0.5), pc(0.99), s[0], s[s.Length - 1]);
    }
    // Mean in linear light of an sRGB-encoded channel (what GearShapes.FINISHES takes as "albedo").
    public static double LinMean(float[] v) {
        double s = 0; foreach (var f in v) s += f <= 0.04045 ? f / 12.92 : Math.Pow((f + 0.055) / 1.055, 2.4);
        return s / v.Length;
    }
    // Means over the pixels whose mask value is at most 'max' (rustpaint's paint: ORM metal <= 0.15).
    public static double LinMeanWhere(float[] v, float[] mask, float max) {
        double s = 0; int c = 0;
        for (int i = 0; i < v.Length; i++) if (mask[i] <= max) { float f = v[i]; s += f <= 0.04045 ? f / 12.92 : Math.Pow((f + 0.055) / 1.055, 2.4); c++; }
        return s / Math.Max(1, c);
    }
    public static double MeanWhere(float[] v, float[] mask, float max) {
        double s = 0; int c = 0;
        for (int i = 0; i < v.Length; i++) if (mask[i] <= max) { s += v[i]; c++; }
        return s / Math.Max(1, c);
    }
    public static double Frac(float[] v, float above) { int c = 0; foreach (var f in v) if (f > above) c++; return (double)c / v.Length; }
    // Tiling check. The mean step across the wrap seam (last column -> first column, last row -> first row) is ranked
    // against the mean steps between interior columns/rows at the same phase modulo 8 px (so woven patterns compare
    // like with like). A seamless tile gives an ordinary rank; a visible seam ranks at or near 100%.
    public static string Seam(AresImg im, float[] v) {
        int W = im.W, H = im.H;
        var rows = new double[H]; var cols = new double[W];
        for (int y = 0; y < H; y++) { int y2 = (y + 1) % H; double s = 0; for (int x = 0; x < W; x++) s += Math.Abs(v[y2 * W + x] - v[y * W + x]); rows[y] = s / W; }
        for (int x = 0; x < W; x++) { int x2 = (x + 1) % W; double s = 0; for (int y = 0; y < H; y++) s += Math.Abs(v[y * W + x2] - v[y * W + x]); cols[x] = s / H; }
        return String.Format("seam rank U {0,4:P0} V {1,4:P0}", Rank(cols, W - 1), Rank(rows, H - 1));
    }
    static double Rank(double[] steps, int seam) {
        int below = 0, n = 0;
        for (int i = seam % 8; i < steps.Length; i += 8) { if (i == seam) continue; n++; if (steps[i] < steps[seam]) below++; }
        return (double)below / Math.Max(1, n);
    }
    // Orientation check: correlates the normal map with the gradient of a channel that follows height.
    public static string Orientation(float[] h, AresImg nrm) {
        int W = nrm.W, H = nrm.H; double cx = 0, cy = 0, vx = 0, vy = 0, nx = 0, ny = 0;
        for (int y = 1; y < H - 1; y++) for (int x = 1; x < W - 1; x++) {
            int i = y * W + x;
            double dx = h[i + 1] - h[i - 1], dr = h[i + W] - h[i - W];
            double r = nrm.R[i] - 0.5, g = nrm.G[i] - 0.5;
            cx += r * -dx; cy += g * dr; vx += dx * dx; vy += dr * dr; nx += r * r; ny += g * g;
        }
        return String.Format("corr(R,-dh/dx) {0:F2}  corr(G,+dh/drow) {1:F2}", cx / Math.Sqrt(vx * nx + 1e-12), cy / Math.Sqrt(vy * ny + 1e-12));
    }
    // 2x2 repeat of a tile at full resolution (pixel copy, no filtering at the joins).
    public static int[] Repeat2(int[] px, int W, int H) {
        var o = new int[4 * W * H];
        for (int y = 0; y < 2 * H; y++) for (int x = 0; x < 2 * W; x++) o[y * 2 * W + x] = px[(y % H) * W + (x % W)];
        return o;
    }
    // Shade albedo with the normal map (OpenGL convention: G = +Y up) and a light from the upper left.
    // Returns ARGB pixels for a tile scaled to 'size' (nearest sampling of a box-filtered source).
    public static int[] Shade(AresImg alb, AresImg nrm, AresImg orm) {
        int W = alb.W, H = alb.H; var px = new int[W * H];
        double lx = -0.45, ly = 0.55, lz = 0.70; double ll = Math.Sqrt(lx * lx + ly * ly + lz * lz); lx /= ll; ly /= ll; lz /= ll;
        double hx = lx, hy = ly, hz = lz + 1; double hl = Math.Sqrt(hx * hx + hy * hy + hz * hz); hx /= hl; hy /= hl; hz /= hl;
        for (int i = 0; i < W * H; i++) {
            double nx = nrm.R[i] * 2 - 1, ny = nrm.G[i] * 2 - 1, nz = nrm.B[i] * 2 - 1;
            double nl = Math.Sqrt(nx * nx + ny * ny + nz * nz); nx /= nl; ny /= nl; nz /= nl;
            double ndl = Math.Max(0, nx * lx + ny * ly + nz * lz);
            double ndh = Math.Max(0, nx * hx + ny * hy + nz * hz);
            double ao = orm.R[i], rough = orm.G[i], metal = orm.B[i];
            double a = alb.R[i];
            double shin = 2.0 / Math.Max(0.02, Math.Pow(rough, 4)) - 2.0;
            double spec = (0.04 * (1 - metal) + a * metal) * Math.Pow(ndh, shin) * (shin + 8) / 8.0 * ndl;
            double diff = a * (1 - metal) * ndl + a * metal * 0.25 * ndl;
            double c = (diff + spec) * 1.15 + a * (0.18 * (1 - metal) + 0.45 * metal) * ao;
            int g = (int)Math.Max(0, Math.Min(255, Math.Pow(Math.Max(0, c), 1.0) * 255));
            px[i] = unchecked((int)0xFF000000) | (g << 16) | (g << 8) | g;
        }
        return px;
    }
    public static Bitmap ToBitmap(int[] px, int W, int H) {
        var bmp = new Bitmap(W, H, PixelFormat.Format32bppArgb);
        var d = bmp.LockBits(new Rectangle(0, 0, W, H), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
        Marshal.Copy(px, 0, d.Scan0, px.Length); bmp.UnlockBits(d); return bmp;
    }
}
'@
}

$Dir = (Resolve-Path $Dir).Path
$mats = 'plate', 'fabric', 'webbing', 'rubber', 'gunmetal', 'polymer', 'carpaint', 'rustpaint'
$shaded = @{}
foreach ($m in $mats) {
    $fa = Join-Path $Dir "$m\Color.png"
    if (-not (Test-Path $fa)) { Write-Host "$m : not exported"; continue }
    $alb = [AresImg]::Load($fa); $orm = [AresImg]::Load((Join-Path $Dir "$m\ORM.png")); $nrm = [AresImg]::Load((Join-Path $Dir "$m\NormalGL.png"))
    Write-Host "== $m ($($alb.W)x$($alb.H))"
    Write-Host ("  albedo    " + [AresTex]::Stats($alb.R) + "   " + [AresTex]::Seam($alb, $alb.R))
    Write-Host ("  albedo linear mean {0:F4}" -f [AresTex]::LinMean($alb.R))
    # Coloured finishes (rustpaint's rust): per channel, and the Rec. 709 luma of the linear means.
    $lr = [AresTex]::LinMean($alb.R); $lg = [AresTex]::LinMean($alb.G); $lb = [AresTex]::LinMean($alb.B)
    if ([math]::Abs($lr - $lb) -gt 0.002) {
        Write-Host ("  albedo linear mean RGB {0:F4} {1:F4} {2:F4}  luma {3:F4}" -f $lr, $lg, $lb, (0.2126 * $lr + 0.7152 * $lg + 0.0722 * $lb))
        Write-Host ("  rust (metal > 0.15): {0:P2}" -f [AresTex]::Frac($orm.B, 0.15))
        # Paint only (metal <= 0.15): what the game divides by, so the paint keeps its shade and the rust only darkens.
        $pr = [AresTex]::LinMeanWhere($alb.R, $orm.B, 0.15); $pg = [AresTex]::LinMeanWhere($alb.G, $orm.B, 0.15); $pb = [AresTex]::LinMeanWhere($alb.B, $orm.B, 0.15)
        Write-Host ("  paint only: albedo linear RGB {0:F4} {1:F4} {2:F4}  luma {3:F4}  roughness {4:F4}  metallic {5:F4}" -f $pr, $pg, $pb,
            (0.2126 * $pr + 0.7152 * $pg + 0.0722 * $pb), [AresTex]::MeanWhere($orm.G, $orm.B, 0.15), [AresTex]::MeanWhere($orm.B, $orm.B, 0.15))
    }
    Write-Host ("  AO        " + [AresTex]::Stats($orm.R) + "   " + [AresTex]::Seam($orm, $orm.R))
    Write-Host ("  roughness " + [AresTex]::Stats($orm.G) + "   " + [AresTex]::Seam($orm, $orm.G))
    Write-Host ("  metallic  " + [AresTex]::Stats($orm.B) + "   metal>0.5: {0:P2}" -f [AresTex]::Frac($orm.B, 0.5))
    Write-Host ("  normal R  " + [AresTex]::Stats($nrm.R) + "   " + [AresTex]::Seam($nrm, $nrm.R))
    Write-Host ("  normal G  " + [AresTex]::Stats($nrm.G) + "   " + [AresTex]::Seam($nrm, $nrm.G))
    Write-Host ("  normal B  " + [AresTex]::Stats($nrm.B))
    Write-Host ("  normal vs AO-as-height: " + [AresTex]::Orientation($orm.R, $nrm) + "  (positive = OpenGL/Godot Y+, raised where AO is high)")
    $shaded[$m] = [AresTex]::Shade($alb, $nrm, $orm)
    $shadedW = $alb.W; $shadedH = $alb.H
}
if ($NoPreview -or $shaded.Count -eq 0) { return }

# Preview: per material a column. Top: 2x2 repeat at half size (shows tiling). Bottom: 1:1 crop of the tile's centre.
$P = 640; $pad = 16; $label = 40
$W = $mats.Count * ($P + $pad) + $pad; $H = $label + $P + $pad + $P + $pad
$sheet = New-Object System.Drawing.Bitmap $W, $H
$g = [System.Drawing.Graphics]::FromImage($sheet)
$g.Clear([System.Drawing.Color]::FromArgb(255, 32, 32, 34))
$g.InterpolationMode = 'HighQualityBicubic'
$font = New-Object System.Drawing.Font 'Segoe UI', 14
$brush = [System.Drawing.Brushes]::Gainsboro
$i = 0
foreach ($m in $mats) {
    if (-not $shaded.ContainsKey($m)) { $i++; continue }
    $x0 = $pad + $i * ($P + $pad)
    $g.DrawString("$m  (top: 2x2 repeat, bottom: 1:1 crop)", $font, $brush, $x0, 8)
    $rep = [AresTex]::ToBitmap([AresTex]::Repeat2($shaded[$m], $shadedW, $shadedH), 2 * $shadedW, 2 * $shadedH)
    $ia = New-Object System.Drawing.Imaging.ImageAttributes
    $ia.SetWrapMode([System.Drawing.Drawing2D.WrapMode]::TileFlipXY)
    $g.DrawImage($rep, (New-Object System.Drawing.Rectangle $x0, $label, $P, $P), 0, 0, $rep.Width, $rep.Height, [System.Drawing.GraphicsUnit]::Pixel, $ia)
    $b = [AresTex]::ToBitmap($shaded[$m], $shadedW, $shadedH)
    $src = New-Object System.Drawing.Rectangle ([int](($b.Width - $P) / 2)), ([int](($b.Height - $P) / 2)), $P, $P
    $g.DrawImage($b, (New-Object System.Drawing.Rectangle $x0, ($label + $P + $pad), $P, $P), $src, [System.Drawing.GraphicsUnit]::Pixel)
    $rep.Dispose(); $b.Dispose(); $i++
}
$g.Dispose()
$outPng = $Preview
$sheet.Save($outPng, [System.Drawing.Imaging.ImageFormat]::Png); $sheet.Dispose()
Write-Host "preview: $outPng"
