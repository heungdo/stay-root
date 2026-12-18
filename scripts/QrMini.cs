// 아주 작은 QR코드 만들기 (바이트 모드, 오류 복원 M 등급, 버전 1~9). 바깥 라이브러리 없이 씁니다.
// 쓰는 곳: scripts/make_app_qr.ps1  (STAY ROOT 앱 내려받기 주소 QR)
// 표준(ISO/IEC 18004)의 순서를 그대로 따라요: 데이터 → 오류 복원 코드 → 배치 → 마스크 → 형식 정보
using System;
using System.Collections.Generic;
using System.Text;

public static class QrMini
{
    // 버전 1~9, M 등급: [전체 코드워드, 블록당 EC 수, 블록 수(1그룹), 1그룹 데이터 수, 블록 수(2그룹), 2그룹 데이터 수]
    static readonly int[][] Table = {
        null,
        new[]{  26, 10, 1, 16, 0,  0 },
        new[]{  44, 16, 1, 28, 0,  0 },
        new[]{  70, 26, 1, 44, 0,  0 },
        new[]{ 100, 18, 2, 32, 0,  0 },
        new[]{ 134, 24, 2, 43, 0,  0 },
        new[]{ 172, 16, 4, 27, 0,  0 },
        new[]{ 196, 18, 4, 31, 0,  0 },
        new[]{ 242, 22, 2, 38, 2, 39 },
        new[]{ 292, 22, 3, 36, 2, 37 },
    };
    static readonly int[][] Align = {
        null, new int[0], new[]{6,18}, new[]{6,22}, new[]{6,26}, new[]{6,30}, new[]{6,34},
        new[]{6,22,38}, new[]{6,24,42}, new[]{6,26,46},
    };
    static readonly int[] Remainder = { 0, 0, 7, 7, 7, 7, 7, 0, 0, 0 };

    public static int LastVersion, LastMask;

    public static bool[,] Encode(string text)
    {
        byte[] data = Encoding.UTF8.GetBytes(text);
        int ver = 0;
        for (int v = 1; v <= 9; v++) {
            int dataCw = Table[v][2] * Table[v][3] + Table[v][4] * Table[v][5];
            if (4 + 8 + data.Length * 8 <= dataCw * 8) { ver = v; break; }
        }
        if (ver == 0) throw new Exception("주소가 너무 길어요");
        int[] t = Table[ver];
        int capacity = t[2] * t[3] + t[4] * t[5];

        // 1) 데이터 비트: 바이트 모드(0100) + 길이(8비트) + 내용 + 끝 표시 + 채움
        var bits = new List<int>();
        Action<int, int> put = (val, len) => { for (int i = len - 1; i >= 0; i--) bits.Add((val >> i) & 1); };
        put(4, 4); put(data.Length, 8);
        foreach (byte b in data) put(b, 8);
        put(0, Math.Min(4, capacity * 8 - bits.Count));
        while (bits.Count % 8 != 0) bits.Add(0);
        var cw = new List<byte>();
        for (int i = 0; i < bits.Count; i += 8) { int x = 0; for (int j = 0; j < 8; j++) x = (x << 1) | bits[i + j]; cw.Add((byte)x); }
        for (int p = 0; cw.Count < capacity; p++) cw.Add((byte)(p % 2 == 0 ? 0xEC : 0x11));

        // 2) 블록으로 나누고 블록마다 리드-솔로몬 오류 복원 코드
        var blocks = new List<byte[]>(); var ecs = new List<byte[]>();
        byte[] div = RsDivisor(t[1]); int k = 0;
        for (int g = 0; g < 2; g++) {
            int count = g == 0 ? t[2] : t[4], len = g == 0 ? t[3] : t[5];
            for (int b = 0; b < count; b++) {
                byte[] blk = cw.GetRange(k, len).ToArray(); k += len;
                blocks.Add(blk); ecs.Add(RsRemainder(blk, div));
            }
        }
        var all = new List<byte>();
        int maxLen = 0; foreach (var b in blocks) maxLen = Math.Max(maxLen, b.Length);
        for (int i = 0; i < maxLen; i++) foreach (var b in blocks) if (i < b.Length) all.Add(b[i]);
        for (int i = 0; i < t[1]; i++) foreach (var e in ecs) all.Add(e[i]);

        // 3) 판에 고정 무늬 그리기
        int n = ver * 4 + 17;
        var m = new bool[n, n]; var fn = new bool[n, n];   // [줄, 칸]
        Action<int, int, bool> set = (r, c, d) => { m[r, c] = d; fn[r, c] = true; };
        for (int i = 0; i < n; i++) { set(6, i, i % 2 == 0); set(i, 6, i % 2 == 0); }
        foreach (var o in new[] { new[]{0,0}, new[]{0,n-7}, new[]{n-7,0} })
            for (int dr = -1; dr <= 7; dr++) for (int dc = -1; dc <= 7; dc++) {
                int r = o[0] + dr, c = o[1] + dc; if (r < 0 || c < 0 || r >= n || c >= n) continue;
                int dist = Math.Max(Math.Abs(dr - 3), Math.Abs(dc - 3));
                set(r, c, dist != 2 && dist != 4);
            }
        int[] al = Align[ver];
        for (int i = 0; i < al.Length; i++) for (int j = 0; j < al.Length; j++) {
            if ((i == 0 && j == 0) || (i == 0 && j == al.Length - 1) || (i == al.Length - 1 && j == 0)) continue;
            for (int dr = -2; dr <= 2; dr++) for (int dc = -2; dc <= 2; dc++)
                set(al[i] + dr, al[j] + dc, Math.Max(Math.Abs(dr), Math.Abs(dc)) != 1);
        }
        DrawFormat(m, fn, n, 0);   // 자리만 잡아 둬요 (나중에 진짜 값으로)
        set(n - 8, 8, true);       // 늘 검은 칸

        // 4) 데이터 지그재그로 채우기
        int bi = 0, total = all.Count * 8;
        for (int right = n - 1; right >= 1; right -= 2) {
            if (right == 6) right = 5;
            for (int vert = 0; vert < n; vert++)
                for (int j = 0; j < 2; j++) {
                    int c = right - j; bool up = ((right + 1) & 2) == 0;
                    int r = up ? n - 1 - vert : vert;
                    if (!fn[r, c] && bi < total) { m[r, c] = ((all[bi >> 3] >> (7 - (bi & 7))) & 1) != 0; bi++; }
                }
        }

        // 5) 마스크 8개 중 벌점이 가장 적은 것
        int best = 0; long bestPen = long.MaxValue; bool[,] bestM = null;
        for (int mask = 0; mask < 8; mask++) {
            var mm = (bool[,])m.Clone();
            for (int r = 0; r < n; r++) for (int c = 0; c < n; c++)
                if (!fn[r, c] && MaskBit(mask, r, c)) mm[r, c] = !mm[r, c];
            DrawFormat(mm, null, n, mask);
            long pen = Penalty(mm, n);
            if (pen < bestPen) { bestPen = pen; best = mask; bestM = mm; }
        }
        LastVersion = ver; LastMask = best;
        return bestM;
    }

    static bool MaskBit(int mask, int y, int x)
    {
        switch (mask) {
            case 0: return (x + y) % 2 == 0;
            case 1: return y % 2 == 0;
            case 2: return x % 3 == 0;
            case 3: return (x + y) % 3 == 0;
            case 4: return (x / 3 + y / 2) % 2 == 0;
            case 5: return x * y % 2 + x * y % 3 == 0;
            case 6: return (x * y % 2 + x * y % 3) % 2 == 0;
            default: return ((x + y) % 2 + x * y % 3) % 2 == 0;
        }
    }

    // 형식 정보: M 등급(00) + 마스크 번호, BCH(15,5), 0x5412로 뒤섞기
    static void DrawFormat(bool[,] m, bool[,] fn, int n, int mask)
    {
        int data = (0 << 3) | mask, rem = data;
        for (int i = 0; i < 10; i++) rem = (rem << 1) ^ ((rem >> 9) * 0x537);
        int bits = ((data << 10) | rem) ^ 0x5412;
        Action<int, int, int> s = (r, c, i) => { m[r, c] = ((bits >> i) & 1) != 0; if (fn != null) fn[r, c] = true; };
        for (int i = 0; i <= 5; i++) s(i, 8, i);
        s(7, 8, 6); s(8, 8, 7); s(8, 7, 8);
        for (int i = 9; i < 15; i++) s(8, 14 - i, i);
        for (int i = 0; i < 8; i++) s(8, n - 1 - i, i);
        for (int i = 8; i < 15; i++) s(n - 15 + i, 8, i);
    }

    static long Penalty(bool[,] m, int n)
    {
        long p = 0;
        for (int pass = 0; pass < 2; pass++)
            for (int a = 0; a < n; a++) {
                int run = 1;
                for (int b = 1; b < n; b++) {
                    bool cur = pass == 0 ? m[a, b] : m[b, a], prev = pass == 0 ? m[a, b - 1] : m[b - 1, a];
                    if (cur == prev) { run++; if (run == 5) p += 3; else if (run > 5) p++; } else run = 1;
                }
            }
        for (int r = 0; r < n - 1; r++) for (int c = 0; c < n - 1; c++)
            if (m[r, c] == m[r, c + 1] && m[r, c] == m[r + 1, c] && m[r, c] == m[r + 1, c + 1]) p += 3;
        // 찾기 무늬와 닮은 1:1:3:1:1 줄
        for (int pass = 0; pass < 2; pass++)
            for (int a = 0; a < n; a++)
                for (int b = 0; b + 11 <= n; b++) {
                    bool[] s = new bool[11];
                    for (int i = 0; i < 11; i++) s[i] = pass == 0 ? m[a, b + i] : m[b + i, a];
                    if (Match(s, new[]{1,0,1,1,1,0,1,0,0,0,0}) || Match(s, new[]{0,0,0,0,1,0,1,1,1,0,1})) p += 40;
                }
        int dark = 0; foreach (bool v in m) if (v) dark++;
        int pct = dark * 100 / (n * n);
        p += Math.Abs(pct - 50) / 5 * 10;
        return p;
    }
    static bool Match(bool[] s, int[] pat) { for (int i = 0; i < pat.Length; i++) if (s[i] != (pat[i] == 1)) return false; return true; }

    static int Mul(int x, int y)
    {
        int z = 0;
        for (int i = 7; i >= 0; i--) { z = (z << 1) ^ ((z >> 7) * 0x11D); z ^= ((y >> i) & 1) * x; }
        return z;
    }
    static byte[] RsDivisor(int degree)
    {
        var r = new byte[degree]; r[degree - 1] = 1; int root = 1;
        for (int i = 0; i < degree; i++) {
            for (int j = 0; j < degree; j++) { r[j] = (byte)Mul(r[j], root); if (j + 1 < degree) r[j] ^= r[j + 1]; }
            root = Mul(root, 2);
        }
        return r;
    }
    static byte[] RsRemainder(byte[] data, byte[] div)
    {
        var r = new byte[div.Length];
        foreach (byte b in data) {
            int f = b ^ r[0];
            Array.Copy(r, 1, r, 0, r.Length - 1); r[r.Length - 1] = 0;
            for (int i = 0; i < r.Length; i++) r[i] ^= (byte)Mul(div[i], f);
        }
        return r;
    }
}
