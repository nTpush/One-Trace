/* 一痕 · 线条肖像算法引擎
 * 全本地 Canvas 2D 运算，无外部依赖
 * 流程：灰度归一化 → 双边滤波 → Sobel/Canny → 结构张量关键点 → 轮廓追踪与 RDP 简化 → 排线阴影 → 矢量落墨
 */
const YihanEngine = (() => {
  'use strict';

  const MAX_WORK = 900; // 工作分辨率上限，兼顾速度与细节

  function clamp(v, lo, hi) { return v < lo ? lo : (v > hi ? hi : v); }

  function makeCanvas(w, h) {
    const c = document.createElement('canvas');
    c.width = w; c.height = h;
    return c;
  }

  function toWorkingCanvas(source) {
    const sw = source.naturalWidth || source.width;
    const sh = source.naturalHeight || source.height;
    const scale = Math.min(1, MAX_WORK / Math.max(sw, sh));
    const w = Math.max(1, Math.round(sw * scale));
    const h = Math.max(1, Math.round(sh * scale));
    const canvas = makeCanvas(w, h);
    const ctx = canvas.getContext('2d', { willReadFrequently: true });
    ctx.fillStyle = '#ffffff';
    ctx.fillRect(0, 0, w, h);
    ctx.drawImage(source, 0, 0, w, h);
    return { canvas, ctx, scale, w, h };
  }

  /* 1. 灰度 + 温和直方图拉伸 */
  function toGray(rgba, w, h) {
    const n = w * h;
    const gray = new Float32Array(n);
    const hist = new Uint32Array(256);
    for (let i = 0; i < n; i++) {
      const p = i * 4;
      const g = 0.299 * rgba[p] + 0.587 * rgba[p + 1] + 0.114 * rgba[p + 2];
      gray[i] = g;
      hist[clamp(Math.round(g), 0, 255)]++;
    }
    let acc = 0, p2 = 0, p98 = 255;
    const loTarget = n * 0.02, hiTarget = n * 0.98;
    for (let i = 0; i < 256; i++) {
      acc += hist[i];
      if (!p2 && acc >= loTarget) p2 = i;
      if (acc >= hiTarget) { p98 = i; break; }
    }
    const lo = Math.min(p2, 60);
    const hi = Math.max(p98, 190);
    const k = 255 / Math.max(1, hi - lo);
    for (let i = 0; i < n; i++) {
      gray[i] = clamp((gray[i] - lo) * k, 0, 255);
    }
    return gray;
  }

  /* 2. 可分离双边滤波（保边去噪） */
  function bilateral(gray, w, h, smooth) {
    const n = w * h;
    if (smooth <= 2) return gray;
    const radius = Math.max(1, Math.round((smooth / 100) * 5));
    const sigmaS = 0.65 * radius;
    const sigmaR = 16 + (smooth / 100) * 52;
    const spatial = new Float32Array(radius * 2 + 1);
    for (let i = -radius; i <= radius; i++) {
      spatial[i + radius] = Math.exp(-(i * i) / (2 * sigmaS * sigmaS));
    }
    const rangeLut = new Float32Array(256);
    for (let d = 0; d < 256; d++) {
      rangeLut[d] = Math.exp(-(d * d) / (2 * sigmaR * sigmaR));
    }
    const tmp = new Float32Array(n);
    const out = new Float32Array(n);
    const rInt = Math.round(radius * 1.5);

    // 水平
    for (let y = 0; y < h; y++) {
      const row = y * w;
      for (let x = 0; x < w; x++) {
        const c = gray[row + x];
        let sum = 0, wsum = 0;
        const x0 = Math.max(0, x - rInt), x1 = Math.min(w - 1, x + rInt);
        for (let xx = x0; xx <= x1; xx++) {
          const sp = spatial[xx - x + radius] || 0;
          if (sp === 0) continue;
          const d = Math.abs(gray[row + xx] - c) | 0;
          const wt = sp * rangeLut[d];
          sum += gray[row + xx] * wt;
          wsum += wt;
        }
        tmp[row + x] = wsum > 0 ? sum / wsum : c;
      }
    }
    // 垂直
    for (let y = 0; y < h; y++) {
      const row = y * w;
      const y0 = Math.max(0, y - rInt), y1 = Math.min(h - 1, y + rInt);
      for (let x = 0; x < w; x++) {
        const c = tmp[row + x];
        let sum = 0, wsum = 0;
        for (let yy = y0; yy <= y1; yy++) {
          const sp = spatial[yy - y + radius] || 0;
          if (sp === 0) continue;
          const d = Math.abs(tmp[yy * w + x] - c) | 0;
          const wt = sp * rangeLut[d];
          sum += tmp[yy * w + x] * wt;
          wsum += wt;
        }
        out[row + x] = wsum > 0 ? sum / wsum : c;
      }
    }
    return out;
  }

  /* 3. Sobel 梯度 + Canny 非极大值抑制与滞后阈值 */
  function canny(smoothed, w, h, detail) {
    const n = w * h;
    const gx = new Float32Array(n);
    const gy = new Float32Array(n);
    const mag = new Float32Array(n);
    const dir = new Uint8Array(n);

    for (let y = 1; y < h - 1; y++) {
      const r0 = (y - 1) * w, r1 = y * w, r2 = (y + 1) * w;
      for (let x = 1; x < w - 1; x++) {
        const a = smoothed[r0 + x - 1], b = smoothed[r0 + x], c = smoothed[r0 + x + 1];
        const d = smoothed[r1 + x - 1],                  f = smoothed[r1 + x + 1];
        const g = smoothed[r2 + x - 1], k = smoothed[r2 + x], l = smoothed[r2 + x + 1];
        const sx = -a + c - 2 * d + 2 * f - g + l;
        const sy = -a - 2 * b - c + g + 2 * k + l;
        const idx = r1 + x;
        gx[idx] = sx; gy[idx] = sy;
        const m = Math.hypot(sx, sy);
        mag[idx] = m;
        const ang = Math.atan2(sy, sx);
        // 量化 4 个方向
        let q = Math.round(ang / (Math.PI / 4));
        if (q < 0) q += 4;
        dir[idx] = q & 3;
      }
    }

    // 非极大值抑制
    const nms = new Float32Array(n);
    for (let y = 1; y < h - 1; y++) {
      const row = y * w;
      for (let x = 1; x < w - 1; x++) {
        const idx = row + x;
        const m = mag[idx];
        if (m <= 0) continue;
        const d = dir[idx];
        let a, b;
        if (d === 0) { a = mag[idx - 1]; b = mag[idx + 1]; }
        else if (d === 2) { a = mag[idx - w]; b = mag[idx + w]; }
        else if (d === 1) { a = mag[idx - w + 1]; b = mag[idx + w - 1]; }
        else { a = mag[idx - w - 1]; b = mag[idx + w + 1]; }
        if (m >= a && m >= b) nms[idx] = m;
      }
    }

    const high = 96 - detail * 0.70;   // detail 62 → ~52.6
    const low = high * 0.40;
    const edge = new Uint8Array(n);
    const stack = new Int32Array(n);
    let sp = 0;

    for (let i = 0; i < n; i++) {
      const m = nms[i];
      if (m >= high) { edge[i] = 2; stack[sp++] = i; }
      else if (m >= low) edge[i] = 1;
    }
    // 滞后连接
    while (sp > 0) {
      const idx = stack[--sp];
      const x = idx % w, y = (idx / w) | 0;
      for (let dy = -1; dy <= 1; dy++) {
        const yy = y + dy;
        if (yy < 0 || yy >= h) continue;
        for (let dx = -1; dx <= 1; dx++) {
          const xx = x + dx;
          if (xx < 0 || xx >= w) continue;
          const ni = yy * w + xx;
          if (edge[ni] === 1) {
            edge[ni] = 2;
            stack[sp++] = ni;
          }
        }
      }
    }
    for (let i = 0; i < n; i++) edge[i] = edge[i] === 2 ? 1 : 0;
    return { gx, gy, mag, edge, high, low };
  }

  /* 4. 结构张量角点响应提取特征关键点 */
  function extractKeypoints(gx, gy, w, h, detail) {
    const n = w * h;
    // 5x5 盒式平滑结构张量（可分离）
    const box = (src) => {
      const tmp = new Float32Array(n);
      const out = new Float32Array(n);
      const R = 2, span = 5;
      for (let y = 0; y < h; y++) {
        const row = y * w;
        let s = 0;
        for (let k = -R; k <= R; k++) s += src[row + clamp(k, 0, w - 1)];
        tmp[row] = s / span;
        for (let x = 1; x < w; x++) {
          s += src[row + Math.min(w - 1, x + R)] - src[row + Math.max(0, x - R - 1)];
          tmp[row + x] = s / span;
        }
      }
      for (let x = 0; x < w; x++) {
        let s = 0;
        for (let k = -R; k <= R; k++) s += tmp[clamp(k, 0, h - 1) * w + x];
        out[x] = s / span;
        for (let y = 1; y < h; y++) {
          s += tmp[Math.min(h - 1, y + R) * w + x] - tmp[Math.max(0, y - R - 1) * w + x];
          out[y * w + x] = s / span;
        }
      }
      return out;
    };

    const Ixx = new Float32Array(n), Iyy = new Float32Array(n), Ixy = new Float32Array(n);
    for (let i = 0; i < n; i++) {
      Ixx[i] = gx[i] * gx[i];
      Iyy[i] = gy[i] * gy[i];
      Ixy[i] = gx[i] * gy[i];
    }
    const sxx = box(Ixx), syy = box(Iyy), sxy = box(Ixy);
    const resp = new Float32Array(n);
    let maxR = 0;
    for (let i = 0; i < n; i++) {
      const t = sxx[i] + syy[i];
      const disc = Math.sqrt((sxx[i] - syy[i]) * (sxx[i] - syy[i]) + 4 * sxy[i] * sxy[i]);
      const r = Math.max(0, (t - disc) * 0.5);
      resp[i] = r;
      if (r > maxR) maxR = r;
    }
    if (maxR <= 0) return [];

    const ratio = 0.008 + (1 - detail / 100) * 0.022;
    const threshold = maxR * ratio;
    // 局部极大值
    const candidates = [];
    for (let y = 3; y < h - 3; y++) {
      const row = y * w;
      for (let x = 3; x < w - 3; x++) {
        const i = row + x;
        const r = resp[i];
        if (r < threshold) continue;
        let isMax = true;
        for (let dy = -2; dy <= 2 && isMax; dy++) {
          const rr = (y + dy) * w;
          for (let dx = -2; dx <= 2; dx++) {
            if (dx === 0 && dy === 0) continue;
            if (resp[rr + x + dx] > r) { isMax = false; break; }
          }
        }
        if (isMax) candidates.push({ x, y, score: r });
      }
    }
    candidates.sort((a, b) => b.score - a.score);

    const minDist = 11 + (1 - detail / 100) * 7;
    const minDist2 = minDist * minDist;
    const cell = Math.ceil(minDist);
    const cols = Math.ceil(w / cell) + 1;
    const grid = new Map();
    const chosen = [];
    const maxPoints = 160;
    for (const c of candidates) {
      if (chosen.length >= maxPoints) break;
      const gx0 = (c.x / cell) | 0, gy0 = (c.y / cell) | 0;
      let ok = true;
      for (let dy = -1; dy <= 1 && ok; dy++) {
        for (let dx = -1; dx <= 1; dx++) {
          const list = grid.get((gy0 + dy) * cols + (gx0 + dx));
          if (!list) continue;
          for (const p of list) {
            const ddx = p.x - c.x, ddy = p.y - c.y;
            if (ddx * ddx + ddy * ddy < minDist2) { ok = false; break; }
          }
          if (!ok) break;
        }
      }
      if (!ok) continue;
      chosen.push(c);
      const key = gy0 * cols + gx0;
      if (!grid.has(key)) grid.set(key, []);
      grid.get(key).push(c);
    }
    chosen.sort((a, b) => a.y - b.y || a.x - b.x);
    return chosen;
  }

  /* 5. Moore 邻域轮廓追踪 + RDP 简化 */
  function traceContours(edge, w, h, detail) {
    const n = w * h;
    const visited = new Uint8Array(n);
    const nb = [
      [1, 0], [1, 1], [0, 1], [-1, 1],
      [-1, 0], [-1, -1], [0, -1], [1, -1]
    ];
    const minLen = Math.max(3, Math.round(8 - detail * 0.05));
    const eps = 0.28 + (1 - detail / 100) * 1.05;
    const contours = [];
    const maxChain = 3000;

    for (let y = 1; y < h - 1; y++) {
      const row = y * w;
      for (let x = 1; x < w - 1; x++) {
        const start = row + x;
        if (!edge[start] || visited[start]) continue;
        const chain = [[x, y]];
        visited[start] = 1;
        let cx = x, cy = y, back = 4; // 从西侧进入
        for (let step = 0; step < maxChain; step++) {
          let found = false;
          for (let k = 1; k <= 8; k++) {
            const d = (back + k) & 7;
            const nx = cx + nb[d][0], ny = cy + nb[d][1];
            if (nx <= 0 || ny <= 0 || nx >= w - 1 || ny >= h - 1) continue;
            const ni = ny * w + nx;
            if (edge[ni] && !visited[ni]) {
              visited[ni] = 1;
              chain.push([nx, ny]);
              cx = nx; cy = ny;
              back = (d + 4) & 7;
              found = true;
              break;
            }
          }
          if (!found) break;
        }
        if (chain.length >= minLen) {
          contours.push(simplifyRDP(chain, eps));
        }
      }
    }
    return contours;
  }

  function simplifyRDP(points, eps) {
    if (points.length <= 2) return points;
    const eps2 = eps * eps;
    const keep = new Uint8Array(points.length);
    keep[0] = 1; keep[points.length - 1] = 1;
    const stack = [[0, points.length - 1]];
    while (stack.length) {
      const [s, e] = stack.pop();
      const a = points[s], b = points[e];
      const dx = b[0] - a[0], dy = b[1] - a[1];
      const len2 = dx * dx + dy * dy;
      let maxD2 = -1, idx = -1;
      for (let i = s + 1; i < e; i++) {
        const p = points[i];
        let t = len2 > 0 ? ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / len2 : 0;
        t = clamp(t, 0, 1);
        const px = a[0] + t * dx - p[0], py = a[1] + t * dy - p[1];
        const d2 = px * px + py * py;
        if (d2 > maxD2) { maxD2 = d2; idx = i; }
      }
      if (maxD2 > eps2 && idx > s && idx < e) {
        keep[idx] = 1;
        stack.push([s, idx], [idx, e]);
      }
    }
    const out = [];
    for (let i = 0; i < points.length; i++) if (keep[i]) out.push(points[i]);
    return out;
  }

  /* 6. 明暗排线阴影（生成可复用的矢量线段） */
  function buildHatching(smoothed, w, h, hatch) {
    if (hatch <= 0) return [];
    const lines = [];
    const spacing = 9.5 - (hatch / 100) * 4.8;
    const tone = 142 + (hatch / 100) * 52;
    const strength = hatch / 100;
    const angles = [-0.68, 0.68]; // 主斜线；暗部叠加交叉线
    const diag = Math.hypot(w, h);
    const cx = w / 2, cy = h / 2;

    angles.forEach((ang, pass) => {
      const cos = Math.cos(ang), sin = Math.sin(ang);
      const nx = -sin, ny = cos;
      const step = pass === 0 ? spacing : spacing * 1.55;
      const limit = diag / 2;
      for (let offset = -limit; offset <= limit; offset += step) {
        let runStart = -1, runDark = 0;
        const sampleStep = 3;
        for (let t = -limit; t <= limit; t += sampleStep) {
          const x = cx + nx * offset + cos * t;
          const y = cy + ny * offset + sin * t;
          let lit = 0;
          if (x >= 0 && y >= 0 && x < w && y < h) {
            const ix = x | 0, iy = y | 0;
            lit = smoothed[iy * w + ix];
          }
          const dark = lit < tone ? clamp((tone - lit) / tone, 0, 1) : 0;
          const eligible = pass === 0 ? dark > 0.12 : dark > 0.42;
          if (eligible) {
            if (runStart < 0) runStart = t;
            runDark = Math.max(runDark, dark);
          } else if (runStart >= 0) {
            pushSegment(runStart, t - sampleStep, offset, darkAvg(runDark, dark), pass);
            runStart = -1; runDark = 0;
          }
        }
        if (runStart >= 0) pushSegment(runStart, limit, offset, runDark, pass);
      }
    });

    function darkAvg(a, b) { return (a + b) * 0.5; }
    function pushSegment(t0, t1, offset, darkness, pass) {
      if (t1 - t0 < 3) return;
      const cos = Math.cos(angles[pass]), sin = Math.sin(angles[pass]);
      const nx = -sin, ny = cos;
      const alpha = clamp((0.10 + darkness * 0.52) * strength * (pass === 0 ? 1 : 0.55), 0.03, 0.55);
      lines.push({
        x1: cx + nx * offset + cos * t0,
        y1: cy + ny * offset + sin * t0,
        x2: cx + nx * offset + cos * t1,
        y2: cy + ny * offset + sin * t1,
        a: alpha
      });
    }
    return lines;
  }

  /* 主处理入口 */
  function process(source, params) {
    const t0 = performance.now();
    const work = toWorkingCanvas(source);
    const { w, h, ctx } = work;
    const src = ctx.getImageData(0, 0, w, h).data;

    const gray = toGray(src, w, h);
    const t1 = performance.now();
    const smoothed = bilateral(gray, w, h, params.smooth);
    const t2 = performance.now();
    const { gx, gy, edge } = canny(smoothed, w, h, params.detail);
    const t3 = performance.now();
    const keypoints = extractKeypoints(gx, gy, w, h, params.detail);
    const t4 = performance.now();
    const contours = traceContours(edge, w, h, params.detail);
    const t5 = performance.now();
    const hatching = buildHatching(smoothed, w, h, params.hatch);
    const t6 = performance.now();

    return {
      width: w, height: h, scale: work.scale,
      sourceCanvas: work.canvas,
      gray, smoothed, edge,
      contours, keypoints, hatching,
      timings: {
        smooth: Math.round(t2 - t1),
        canny: Math.round(t3 - t2),
        keypoints: Math.round(t4 - t3),
        contours: Math.round(t5 - t4),
        hatch: Math.round(t6 - t5),
        total: Math.round(t6 - t0)
      }
    };
  }

  /* 纸纹（轻量噪点，缓存） */
  let grainPattern = null;
  function getGrain(ctx) {
    if (!grainPattern) {
      const c = makeCanvas(96, 96);
      const g = c.getContext('2d');
      const img = g.createImageData(96, 96);
      let seed = 1337;
      for (let i = 0; i < img.data.length; i += 4) {
        seed = (seed * 1664525 + 1013904223) >>> 0;
        const v = (seed >>> 24) & 255;
        img.data[i] = 60; img.data[i + 1] = 50; img.data[i + 2] = 40;
        img.data[i + 3] = v > 215 ? 10 : 0;
      }
      g.putImageData(img, 0, 0);
      grainPattern = c;
    }
    return ctx.createPattern(grainPattern, 'repeat');
  }

  function drawPaper(ctx, w, h, paper) {
    if (paper === 'transparent') {
      ctx.clearRect(0, 0, w, h);
      return;
    }
    ctx.fillStyle = paper;
    ctx.fillRect(0, 0, w, h);
    ctx.fillStyle = getGrain(ctx);
    ctx.fillRect(0, 0, w, h);
  }

  function drawKeypoints(ctx, keypoints, accent, scale) {
    ctx.save();
    ctx.fillStyle = accent;
    ctx.strokeStyle = accent;
    for (const p of keypoints) {
      ctx.beginPath();
      ctx.arc(p.x, p.y, 2.1 * scale, 0, Math.PI * 2);
      ctx.fill();
      ctx.globalAlpha = 0.45;
      ctx.beginPath();
      ctx.arc(p.x, p.y, 5.2 * scale, 0, Math.PI * 2);
      ctx.lineWidth = 0.7 * scale;
      ctx.stroke();
      ctx.globalAlpha = 1;
    }
    ctx.restore();
  }

  function drawContours(ctx, contours, ink, lineWidth) {
    ctx.save();
    ctx.strokeStyle = ink;
    ctx.lineWidth = lineWidth;
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.globalAlpha = 0.94;
    ctx.beginPath();
    for (const c of contours) {
      if (c.length < 2) continue;
      ctx.moveTo(c[0][0], c[0][1]);
      for (let i = 1; i < c.length; i++) ctx.lineTo(c[i][0], c[i][1]);
    }
    ctx.stroke();
    ctx.restore();
  }

  function drawHatching(ctx, hatching, ink, lineWidth) {
    ctx.save();
    ctx.strokeStyle = ink;
    ctx.lineWidth = Math.max(0.35, lineWidth * 0.42);
    ctx.lineCap = 'round';
    // 按墨色深浅分 4 档绘制，保留明暗层次
    const buckets = [[], [], [], []];
    for (const l of hatching) {
      const b = clamp(Math.floor(l.a * 7), 0, 3);
      buckets[b].push(l);
    }
    const alphas = [0.10, 0.20, 0.33, 0.50];
    buckets.forEach((list, b) => {
      if (!list.length) return;
      ctx.globalAlpha = alphas[b];
      ctx.beginPath();
      for (const l of list) {
        ctx.moveTo(l.x1, l.y1);
        ctx.lineTo(l.x2, l.y2);
      }
      ctx.stroke();
    });
    ctx.restore();
  }

  /* 渲染线条肖像 */
  function renderPortrait(ctx, result, params, opts = {}) {
    const { width: w, height: h } = result;
    const lw = params.weight / 10;
    drawPaper(ctx, w, h, params.paper);
    if (params.hatch > 0) drawHatching(ctx, result.hatching, params.ink, lw);
    drawContours(ctx, result.contours, params.ink, lw);
    if (opts.showPoints) drawKeypoints(ctx, result.keypoints, '#b23b2a', 1);
  }

  /* 渲染特征分析图 */
  function renderAnalysis(ctx, result, opts = {}) {
    const { width: w, height: h } = result;
    ctx.clearRect(0, 0, w, h);
    ctx.fillStyle = '#ffffff';
    ctx.fillRect(0, 0, w, h);
    ctx.globalAlpha = 0.72;
    ctx.drawImage(result.sourceCanvas, 0, 0);
    ctx.globalAlpha = 1;
    drawContours(ctx, result.contours, '#2f5d7c', 0.75);
    drawKeypoints(ctx, result.keypoints, '#c23a26', 1);
  }

  /* 生成 SVG 矢量 */
  function buildSVG(result, params, opts = {}) {
    const { width: w, height: h } = result;
    const ink = params.ink;
    const lw = (params.weight / 10).toFixed(2);
    const parts = [
      `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}">`,
      `<title>一痕 · 线条肖像</title>`
    ];
    if (params.paper !== 'transparent') {
      parts.push(`<rect width="${w}" height="${h}" fill="${params.paper}"/>`);
    }
    if (result.hatching.length) {
      parts.push(`<g stroke="${ink}" stroke-width="${(lw * 0.42).toFixed(2)}" stroke-linecap="round" fill="none">`);
      for (const l of result.hatching) {
        parts.push(`<line x1="${l.x1.toFixed(1)}" y1="${l.y1.toFixed(1)}" x2="${l.x2.toFixed(1)}" y2="${l.y2.toFixed(1)}" stroke-opacity="${l.a.toFixed(2)}"/>`);
      }
      parts.push('</g>');
    }
    parts.push(`<g stroke="${ink}" stroke-width="${lw}" stroke-linecap="round" stroke-linejoin="round" fill="none" stroke-opacity="0.94">`);
    for (const c of result.contours) {
      if (c.length < 2) continue;
      let d = `M${c[0][0].toFixed(1)} ${c[0][1].toFixed(1)}`;
      for (let i = 1; i < c.length; i++) d += `L${c[i][0].toFixed(1)} ${c[i][1].toFixed(1)}`;
      parts.push(`<path d="${d}"/>`);
    }
    parts.push('</g>');
    if (opts.showPoints) {
      parts.push(`<g fill="#b23b2a">`);
      for (const p of result.keypoints) {
        parts.push(`<circle cx="${p.x}" cy="${p.y}" r="2.1"/>`);
      }
      parts.push('</g>');
    }
    parts.push('</svg>');
    return parts.join('\n');
  }

  return { process, renderPortrait, renderAnalysis, buildSVG, makeCanvas };
})();
