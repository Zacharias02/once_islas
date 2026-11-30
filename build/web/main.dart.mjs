// Compiles a dart2wasm-generated main module from `source` which can then
// be instantiated via the `instantiate` method.
//
// `source` needs to be a `Response` object (or promise thereof) e.g. created
// via the `fetch()` JS API.
export async function compileStreaming(source) {
  const builtins = {builtins: ['js-string'], importedStringConstants: ''};
  return new CompiledApp(
      await _compileStreaming(source, builtins), builtins);
}

// Compiles a dart2wasm-generated wasm module from `bytes` which is then
// instantiable via the `instantiate` method.
export async function compile(bytes) {
  const builtins = {builtins: ['js-string'], importedStringConstants: ''};
  return new CompiledApp(await WebAssembly.compile(bytes, builtins), builtins);
}

let _isCompileStreamingSupported;
async function _compileStreaming(source, builtins) {
  _isCompileStreamingSupported ??= WebAssembly.compileStreaming(
    new Response(
      new Uint8Array([0,97,115,109,1,0,0,0,1,4,1,96,0,0,2,23,1,14,119,97,115,109,58,106,115,45,115,116,114,105,110,103,4,99,97,115,116,0,0]),
      {headers: {'Content-Type': 'application/wasm'}},
    ),
    builtins,
  ).then(() => false, (e) => e instanceof WebAssembly.CompileError);
  if (await _isCompileStreamingSupported) {
    return WebAssembly.compileStreaming(source, builtins);
  }
  return WebAssembly.compile(await (await source).arrayBuffer(), builtins);
}

class CompiledApp {
  constructor(module, builtins) {
    this.module = module;
    this.builtins = builtins;
  }

  // The second argument is an options object containing:
  // `loadDeferredModules` is a JS function that takes an array of module names
  //   matching wasm files produced by the dart2wasm compiler. It also takes a
  //   callback that should be invoked for each loaded module with 2 arguments:
  //   (1) the module name, (2) the loaded module in a format supported by
  //   `WebAssembly.compile` or `WebAssembly.compileStreaming`. The callback
  //   returns a Promise that resolves when the module is instantiated.
  //   loadDeferredModules should return a Promise that resolves when all the
  //   modules have been loaded and the callback promises have resolved.
  // `loadDeferredId` is a JS function that takes load ID produced by the
  //   compiler when the `use-load-ids` option is passed. Each load ID maps to
  //   one or more wasm files as specified in the emitted JSON file. It also
  //   takes a callback that should be invoked for each loaded module with 2
  //   arguments: (1) the module name, (2) the loaded module in a format
  //   supported by `WebAssembly.compile` or `WebAssembly.compileStreaming`.
  //   The callback returns a Promise that resolves when the module is
  //   instantiated.
  //   loadDeferredId should return a Promise that resolves when all the
  //   modules have been loaded and the callback promises have resolved.
  async instantiate(additionalImports, {loadDeferredModules, loadDeferredId} = {}) {
    let dartInstance;

    // Prints to the console
    function printToConsole(value) {
      if (typeof dartPrint == "function") {
        dartPrint(value);
        return;
      }
      if (typeof console == "object" && typeof console.log != "undefined") {
        console.log(value);
        return;
      }
      if (typeof print == "function") {
        print(value);
        return;
      }

      throw "Unable to print message: " + value;
    }

    // A special symbol attached to functions that wrap Dart functions.
    const jsWrappedDartFunctionSymbol = Symbol("JSWrappedDartFunction");

    function finalizeWrapper(dartFunction, wrapped) {
      wrapped.dartFunction = dartFunction;
      wrapped[jsWrappedDartFunctionSymbol] = true;
      return wrapped;
    }

    // Imports
    const dart2wasm = {
            AB: (decoder, codeUnits) => decoder.decode(codeUnits),
      AC: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Float64Array) return 1;
        return 2;
      },
      AD: (x0,x1,x2) => x0.addEventListener(x1,x2),
      AE: s => {
        if (!/^\s*[+-]?(?:Infinity|NaN|(?:\.\d+|\d+(?:\.\d*)?)(?:[eE][+-]?\d+)?)\s*$/.test(s)) {
          return NaN;
        }
        return parseFloat(s);
      },
      AF: (x0,x1) => { x0.className = x1 },
      AG: (x0,x1) => x0.observe(x1),
      AH: x0 => x0.height,
      AI: (x0,x1,x2,x3) => x0.bufferSubData(x1,x2,x3),
      AJ: (x0,x1,x2,x3,x4,x5,x6,x7,x8,x9) => x0.drawImage(x1,x2,x3,x4,x5,x6,x7,x8,x9),
      AK: x0 => x0.createVertexArray(),
      AL: (x0,x1) => { x0.playbackRate = x1 },
      AM: (x0,x1) => { x0.spellcheck = x1 },
      B: s => printToConsole(s),
      BB: (o, start, length) => new Uint8Array(o.buffer, o.byteOffset + start, length),
      BC: (t, s) => t.set(s),
      BD: (x0,x1) => x0.go(x1),
      BE: (x0,x1) => x0.removeProperty(x1),
      BF: (x0,x1) => { x0.tabIndex = x1 },
      BG: (wasmFunction,f) => finalizeWrapper(f, function(x0,x1) { return wasmFunction(f,arguments.length,x0,x1) }),
      BH: x0 => x0.width,
      BI: (x0,x1) => x0.bindVertexArray(x1),
      BJ: (x0,x1) => x0.getContext(x1),
      BK: (x0,x1,x2) => x0.attachShader(x1,x2),
      BL: (x0,x1) => { x0.volume = x1 },
      BM: (x0,x1) => { x0.disabled = x1 },
      C: Function.prototype.call.bind(Number.prototype.toString),
      CB: () => new TextDecoder("utf-8", {fatal: true}),
      CC: Function.prototype.call.bind(DataView.prototype.setFloat32),
      CD: (x0,x1) => x0.append(x1),
      CE: (x0,x1) => x0.appendChild(x1),
      CF: (x0,x1) => { x0.action = x1 },
      CG: x0 => new ResizeObserver(x0),
      CH: x0 => x0.clientHeight,
      CI: (x0,x1,x2) => x0.bindBuffer(x1,x2),
      CJ: x0 => x0.displayHeight,
      CK: (x0,x1) => x0.linkProgram(x1),
      CL: (x0,x1) => { x0.src = x1 },
      CM: x0 => x0.canvasKitMaximumSurfaces,
      D: Function.prototype.call.bind(BigInt.prototype.toString),
      DB: () => new TextDecoder("utf-8", {fatal: false}),
      DC: Function.prototype.call.bind(DataView.prototype.getFloat32),
      DD: (x0,x1) => { x0.textContent = x1 },
      DE: x0 => x0.debugShowSemanticsNodes,
      DF: (x0,x1) => { x0.method = x1 },
      DG: x0 => globalThis.parseFloat(x0),
      DH: x0 => x0.clientWidth,
      DI: x0 => x0.createBuffer(),
      DJ: x0 => x0.format,
      DK: (x0,x1,x2) => x0.getProgramParameter(x1,x2),
      DL: (x0,x1) => x0.createElement(x1),
      DM: x0 => x0.hostElement,
      E: (exn) => {
        let stackString = exn.toString();
        let frames = stackString.split('\n');
        let drop = 4;
        if (frames[0].startsWith('Error')) {
            drop += 1;
        }
        return frames.slice(drop).join('\n');
      },
      EB: s => s.toUpperCase(),
      EC: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Float32Array) return 1;
        return 2;
      },
      ED: (ms, c) =>
      setTimeout(() => dartInstance.exports.$invokeCallback(c),ms),
      EE: (o, c) => o instanceof c,
      EF: (x0,x1) => { x0.noValidate = x1 },
      EG: (x0,x1) => x0.getComputedStyle(x1),
      EH: x0 => x0.innerWidth,
      EI: (x0,x1,x2,x3) => x0.bufferData(x1,x2,x3),
      EJ: x0 => x0.height,
      EK: (x0,x1) => x0.getProgramInfoLog(x1),
      EL: () => globalThis.document,
      EM: x0 => x0.location,
      F: () => new Error().stack,
      FB: Object.is,
      FC: Function.prototype.call.bind(DataView.prototype.getUint32),
      FD: x0 => x0.parentElement,
      FE: x0 => x0.vendor,
      FF: x0 => x0.isConnected,
      FG: x0 => x0.documentElement,
      FH: (x0,x1) => x0.removeChild(x1),
      FI: (x0,x1) => new OffscreenCanvas(x0,x1),
      FJ: (x0,x1,x2,x3,x4) => x0.getImageData(x1,x2,x3,x4),
      FK: (x0,x1,x2) => x0.getUniformLocation(x1,x2),
      FL: x0 => ({type: x0}),
      FM: (x0,x1) => x0.getModifierState(x1),
      G: s => JSON.stringify(s),
      GB: (x0,x1) => x0.test(x1),
      GC: Function.prototype.call.bind(DataView.prototype.setUint32),
      GD: (x0,x1) => x0.querySelectorAll(x1),
      GE: (x0,x1) => x0.createTextNode(x1),
      GF: x0 => x0.click(),
      GG: x0 => x0.computedStyleMap(),
      GH: x0 => x0.firstChild,
      GI: (x0,x1,x2,x3,x4) => ({alpha: x0,depth: x1,stencil: x2,antialias: x3,preserveDrawingBuffer: x4}),
      GJ: x0 => x0.data,
      GK: x0 => x0.height,
      GL: (x0,x1) => new Blob(x0,x1),
      GM: x0 => x0.metaKey,
      H: Function.prototype.call.bind(Number.prototype.toString),
      HB: x0 => x0.index,
      HC: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Uint32Array) return 1;
        return 2;
      },
      HD: x0 => x0.length,
      HE: (x0,x1) => { x0.nonce = x1 },
      HF: (x0,x1) => x0.getElementsByClassName(x1),
      HG: (x0,x1) => x0.get(x1),
      HH: x0 => x0.viewConstraints,
      HI: (x0,x1,x2) => x0.getContext(x1,x2),
      HJ: x0 => x0.naturalHeight,
      HK: x0 => x0.width,
      HL: x0 => globalThis.URL.createObjectURL(x0),
      HM: x0 => x0.altKey,
      I: Function.prototype.call.bind(String.prototype.indexOf),
      IB: (x0,x1) => x0[x1],
      IC: Function.prototype.call.bind(DataView.prototype.getInt32),
      ID: (x0,x1) => x0.item(x1),
      IE: x0 => x0.nonce,
      IF: (jsArray, jsArrayOffset, wasmArray, wasmArrayOffset, length) => {
        const setValue = dartInstance.exports.$wasmF32ArraySet;
        for (let i = 0; i < length; i++) {
          setValue(wasmArray, wasmArrayOffset + i, jsArray[jsArrayOffset + i]);
        }
      },
      IG: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      IH: x0 => x0.hostElement,
      II: (x0,x1) => x0.getExtension(x1),
      IJ: x0 => x0.naturalWidth,
      IK: (x0,x1) => ({premultiplyAlpha: x0,colorSpaceConversion: x1}),
      IL: (x0,x1) => x0.getRandomValues(x1),
      IM: x0 => x0.ctrlKey,
      J: (s, p, i) => s.lastIndexOf(p, i),
      JB: x0 => x0.flags,
      JC: Function.prototype.call.bind(DataView.prototype.setInt32),
      JD: x0 => x0.userAgent,
      JE: () => globalThis.window.flutterConfiguration,
      JF: (jsArray, jsArrayOffset, wasmArray, wasmArrayOffset, length) => {
        const setValue = dartInstance.exports.$wasmF64ArraySet;
        for (let i = 0; i < length; i++) {
          setValue(wasmArray, wasmArrayOffset + i, jsArray[jsArrayOffset + i]);
        }
      },
      JG: x0 => x0.matches,
      JH: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      JI: (x0,x1,x2) => x0.clipControlEXT(x1,x2),
      JJ: x0 => x0.displayWidth,
      JK: (x0,x1) => { x0.resizeQuality = x1 },
      JL: () => globalThis.crypto,
      JM: x0 => x0.isComposing,
      K: (exn) => {
        if (exn instanceof Error) {
          return exn.stack;
        } else {
          return null;
        }
      },
      KB: (a, i, v) => a[i] = v,
      KC: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Int32Array) return 1;
        return 2;
      },
      KD: x0 => x0.maxTouchPoints,
      KE: (x0,x1) => x0.attachShadow(x1),
      KF: (x0,x1) => x0.contains(x1),
      KG: (x0,x1) => x0.matchMedia(x1),
      KH: x0 => ({runApp: x0}),
      KI: (x0,x1) => x0.getParameter(x1),
      KJ: x0 => x0.width,
      KK: (x0,x1) => { x0.resizeHeight = x1 },
      KL: l => new DataView(new ArrayBuffer(l)),
      KM: x0 => x0.code,
      L: o => o === undefined,
      LB: (l, r) => l === r,
      LC: o => o instanceof Uint16Array,
      LD: x0 => x0.platform,
      LE: x0 => x0.preventDefault(),
      LF: (s) => +s,
      LG: x0 => x0.matches,
      LH: Function.prototype.call.bind(DataView.prototype.setBigInt64),
      LI: (o, t) => typeof o === t,
      LJ: x0 => x0.close(),
      LK: (x0,x1) => { x0.resizeWidth = x1 },
      LL: Function.prototype.call.bind(DataView.prototype.getBigUint64),
      LM: x0 => x0.repeat,
      M: o => String(o),
      MB: (jsArray, jsArrayOffset, wasmArray, wasmArrayOffset, length) => {
        const setValue = dartInstance.exports.$wasmI8ArraySet;
        for (let i = 0; i < length; i++) {
          setValue(wasmArray, wasmArrayOffset + i, jsArray[jsArrayOffset + i]);
        }
      },
      MC: Function.prototype.call.bind(DataView.prototype.getUint16),
      MD: x0 => x0.navigator,
      ME: (x0,x1) => x0.contains(x1),
      MF: x0 => x0.target,
      MG: x0 => x0.timeStamp,
      MH: Function.prototype.call.bind(DataView.prototype.getBigInt64),
      MI: x0 => ({cache: x0}),
      MJ: (x0,x1,x2) => x0.set(x1,x2),
      MK: (x0,x1,x2,x3,x4,x5,x6,x7,x8,x9,x10) => x0.blitFramebuffer(x1,x2,x3,x4,x5,x6,x7,x8,x9,x10),
      ML: x0 => x0.clearMarks(),
      MM: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      N: (c) =>
      queueMicrotask(() => dartInstance.exports.$invokeCallback(c)),
      NB: (jsArray, jsArrayOffset, wasmArray, wasmArrayOffset, length) => {
        const setValue = dartInstance.exports.$wasmI16ArraySet;
        for (let i = 0; i < length; i++) {
          setValue(wasmArray, wasmArrayOffset + i, jsArray[jsArrayOffset + i]);
        }
      },
      NC: Function.prototype.call.bind(DataView.prototype.setUint16),
      ND: s => new Date(s * 1000).getTimezoneOffset() * 60,
      NE: (x0,x1) => x0.focus(x1),
      NF: (x0,x1) => x0.dispatchEvent(x1),
      NG: (x0,x1) => x0.hasAttribute(x1),
      NH: (o, start, length) => new BigInt64Array(o.buffer, o.byteOffset + start, length),
      NI: (x0,x1,x2) => x0.fetch(x1,x2),
      NJ: (o, p, v) => o[p] = v,
      NK: (x0,x1,x2,x3,x4,x5) => x0.bindBufferRange(x1,x2,x3,x4,x5),
      NL: x0 => x0.clearMeasures(),
      NM: x0 => x0.extraAssets,
      O: (x0,x1) => x0.didCreateEngineInitializer(x1),
      OB: (jsArray, jsArrayOffset, wasmArray, wasmArrayOffset, length) => {
        const setValue = dartInstance.exports.$wasmI32ArraySet;
        for (let i = 0; i < length; i++) {
          setValue(wasmArray, wasmArrayOffset + i, jsArray[jsArrayOffset + i]);
        }
      },
      OC: o => o instanceof Int16Array,
      OD: Date.now,
      OE: (x0,x1) => x0.closest(x1),
      OF: (x0,x1) => x0.createEvent(x1),
      OG: x0 => x0.type,
      OH: () => typeof dartUseDateNowForTicks !== "undefined",
      OI: x0 => x0.arrayBuffer(),
      OJ: (x0,x1,x2,x3,x4,x5) => x0.createImageBitmap(x1,x2,x3,x4,x5),
      OK: (x0,x1,x2,x3,x4,x5) => x0.uniformMatrix4fv(x1,x2,x3,x4,x5),
      OL: (x0,x1) => x0.parse(x1),
      OM: x0 => x0.fontManifest,
      P: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      PB: Function.prototype.call.bind(String.prototype.toLowerCase),
      PC: Function.prototype.call.bind(DataView.prototype.getInt16),
      PD: (x0,x1,x2) => x0.setAttribute(x1,x2),
      PE: (x0,x1) => x0.getAttribute(x1),
      PF: (x0,x1,x2,x3) => x0.initEvent(x1,x2,x3),
      PG: (x0,x1) => x0.getModifierState(x1),
      PH: () => Date.now(),
      PI: x0 => x0.status,
      PJ: (x0,x1,x2) => x0.createImageBitmap(x1,x2),
      PK: (x0,x1,x2,x3,x4,x5) => x0.uniformMatrix2fv(x1,x2,x3,x4,x5),
      PL: (x0,x1,x2) => x0.mark(x1,x2),
      PM: x0 => x0.assetManifest,
      Q: (wasmFunction,f) => finalizeWrapper(f, function() { return wasmFunction(f,arguments.length) }),
      QB: (x0,x1,x2,x3) => x0.pushState(x1,x2,x3),
      QC: Function.prototype.call.bind(DataView.prototype.setInt16),
      QD: (x0,x1,x2,x3) => x0.setProperty(x1,x2,x3),
      QE: x0 => x0.activeElement,
      QF: x0 => x0.readText(),
      QG: x0 => x0.buttons,
      QH: () => 1000 * performance.now(),
      QI: x0 => x0.ok,
      QJ: (x0,x1) => x0.createImageBitmap(x1),
      QK: (x0,x1,x2,x3,x4,x5) => x0.uniformMatrix3fv(x1,x2,x3,x4,x5),
      QL: (x0,x1,x2,x3) => x0.measure(x1,x2,x3),
      QM: x0 => x0.buildConfig,
      R: (x0,x1) => ({initializeEngine: x0,autoStart: x1}),
      RB: () => ({}),
      RC: o => o instanceof Uint8ClampedArray,
      RD: x0 => x0.style,
      RE: (x0,x1) => x0.add(x1),
      RF: x0 => x0.clipboard,
      RG: x0 => x0.ctrlKey,
      RH: x0 => new Uint8Array(x0),
      RI: () => globalThis.window,
      RJ: x0 => new Blob(x0),
      RK: (x0,x1,x2,x3,x4) => x0.uniform1fv(x1,x2,x3,x4),
      RL: (o) => {
        const typeofValue = typeof o;
        return (typeofValue === 'object') ||
            typeofValue === 'function';
      },
      RM: x0 => x0.length,
      S: (wasmFunction,f) => finalizeWrapper(f, function(x0,x1) { return wasmFunction(f,arguments.length,x0,x1) }),
      SB: (o, p, v) => o[p] = v,
      SC: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Uint8Array) return 1;
        return 2;
      },
      SD: (x0,x1) => x0.createElement(x1),
      SE: x0 => x0.classList,
      SF: (x0,x1) => x0.writeText(x1),
      SG: x0 => x0.getBoundingClientRect(),
      SH: (x0,x1,x2) => x0.slice(x1,x2),
      SI: (x0,x1) => x0.createShader(x1),
      SJ: x0 => x0.close(),
      SK: (x0,x1,x2,x3,x4) => x0.uniform2fv(x1,x2,x3,x4),
      SL: () => globalThis.JSON,
      SM: x0 => x0.getReader(),
      T: x0 => new Promise(x0),
      TB: () => [],
      TC: Function.prototype.call.bind(DataView.prototype.setInt8),
      TD: x0 => x0.body,
      TE: x0 => x0.data,
      TF: x0 => x0.unlock(),
      TG: x0 => x0.y,
      TH: (x0,x1) => x0.decode(x1),
      TI: (x0,x1,x2) => x0.shaderSource(x1,x2),
      TJ: (x0,x1) => { x0.src = x1 },
      TK: (x0,x1,x2,x3,x4) => x0.uniform3fv(x1,x2,x3,x4),
      TL: x0 => x0.clearMarks,
      TM: x0 => x0.value,
      U: (x0,x1,x2) => x0.call(x1,x2),
      UB: (a, i) => a.push(i),
      UC: Function.prototype.call.bind(DataView.prototype.getInt8),
      UD: x0 => x0.remove(),
      UE: x0 => x0.scrollTop,
      UF: (x0,x1) => x0.lock(x1),
      UG: x0 => x0.x,
      UH: (x0,x1) => x0.adoptText(x1),
      UI: (x0,x1) => x0.compileShader(x1),
      UJ: x0 => x0.duration,
      UK: (x0,x1,x2,x3,x4) => x0.uniform4fv(x1,x2,x3,x4),
      UL: x0 => x0.clearMeasures,
      UM: x0 => x0.done,
      V: (constructor, args) => {
        const factoryFunction = constructor.bind.apply(
            constructor, [null, ...args]);
        return new factoryFunction();
      },
      VB: x0 => x0.random(),
      VC: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Int8Array) return 1;
        return 2;
      },
      VD: (x0,x1) => x0.getPropertyValue(x1),
      VE: (handle) => clearTimeout(handle),
      VF: x0 => x0.orientation,
      VG: x0 => x0.top,
      VH: x0 => x0.first(),
      VI: (x0,x1,x2) => x0.getShaderParameter(x1,x2),
      VJ: (x0,x1) => ({frameIndex: x0,completeFramesOnly: x1}),
      VK: (x0,x1,x2,x3) => x0.texParameterf(x1,x2,x3),
      VL: x0 => x0.mark,
      VM: x0 => x0.read(),
      W: x0 => new Array(x0),
      WB: () => globalThis.Math,
      WC: (o, start, length) => new Float64Array(o.buffer, o.byteOffset + start, length),
      WD: (x0,x1) => x0.warn(x1),
      WE: (x0,x1) => x0.removeAttribute(x1),
      WF: (x0,x1) => x0.querySelector(x1),
      WG: x0 => x0.left,
      WH: x0 => x0.next(),
      WI: (x0,x1) => x0.getShaderInfoLog(x1),
      WJ: (x0,x1) => x0.decode(x1),
      WK: (x0,x1,x2,x3) => x0.bindBufferBase(x1,x2,x3),
      WL: x0 => x0.measure,
      WM: x0 => x0.body,
      X: o => [o],
      XB: b => !!b,
      XC: (o, start, length) => new Float32Array(o.buffer, o.byteOffset + start, length),
      XD: x0 => x0.console,
      XE: (x0,x1) => { x0.value = x1 },
      XF: (x0,x1) => { x0.content = x1 },
      XG: x0 => x0.offsetTop,
      XH: x0 => x0.current(),
      XI: (x0,x1) => x0.deleteShader(x1),
      XJ: x0 => x0.image,
      XK: (x0,x1) => x0.deleteProgram(x1),
      XL: () => globalThis.performance,
      XM: x0 => x0.assetBase,
      Y: (o0, o1) => [o0, o1],
      YB: x0 => new Int8Array(x0),
      YC: (o, start, length) => new Uint32Array(o.buffer, o.byteOffset + start, length),
      YD: (x0,x1) => { x0.id = x1 },
      YE: (x0,x1) => { x0.value = x1 },
      YF: x0 => x0.head,
      YG: x0 => x0.scrollLeft,
      YH: (x0,x1) => new Intl.v8BreakIterator(x0,x1),
      YI: (x0,x1,x2,x3,x4,x5,x6,x7,x8) => x0.compressedTexSubImage2D(x1,x2,x3,x4,x5,x6,x7,x8),
      YJ: x0 => x0.close(),
      YK: (x0,x1,x2,x3) => x0.bindAttribLocation(x1,x2,x3),
      YL: (x0,x1) => x0.cullFace(x1),
      YM: x0 => x0.loader,
      Z: (o0, o1, o2) => [o0, o1, o2],
      ZB: (jsArray, jsArrayOffset, wasmArray, wasmArrayOffset, length) => {
        const getValue = dartInstance.exports.$wasmI8ArrayGet;
        for (let i = 0; i < length; i++) {
          jsArray[jsArrayOffset + i] = getValue(wasmArray, wasmArrayOffset + i);
        }
      },
      ZC: (o, start, length) => new Int32Array(o.buffer, o.byteOffset + start, length),
      ZD: s => s.trimLeft(),
      ZE: x0 => x0.value,
      ZF: (x0,x1) => { x0.name = x1 },
      ZG: x0 => x0.offsetLeft,
      ZH: x0 => x0.v8BreakIterator,
      ZI: (x0,x1,x2,x3,x4,x5,x6,x7,x8,x9) => x0.texSubImage2D(x1,x2,x3,x4,x5,x6,x7,x8,x9),
      ZJ: (x0,x1,x2,x3,x4) => ({type: x0,data: x1,premultiplyAlpha: x2,colorSpaceConversion: x3,preferAnimation: x4}),
      ZK: (x0,x1,x2) => x0.uniform1f(x1,x2),
      ZL: (x0,x1,x2,x3,x4,x5) => x0.drawElementsInstanced(x1,x2,x3,x4,x5),
      ZM: () => globalThis._flutter,
      a: (o0, o1, o2, o3) => [o0, o1, o2, o3],
      aB: x0 => new Uint8Array(x0),
      aC: (o, start, length) => new Uint16Array(o.buffer, o.byteOffset + start, length),
      aD: (o, p, r) => o.replace(p, () => r),
      aE: x0 => x0.selectionDirection,
      aF: (x0,x1) => { x0.title = x1 },
      aG: x0 => x0.offsetParent,
      aH: () => globalThis.Intl,
      aI: (x0,x1) => x0.activeTexture(x1),
      aJ: x0 => new window.ImageDecoder(x0),
      aK: (x0,x1,x2) => x0.getUniformBlockIndex(x1,x2),
      aL: (x0,x1,x2,x3,x4) => x0.drawElements(x1,x2,x3,x4),
      b: (x0,x1,x2) => { x0[x1] = x2 },
      bB: x0 => new Uint8ClampedArray(x0),
      bC: (o, start, length) => new Int16Array(o.buffer, o.byteOffset + start, length),
      bD: (o, p, r) => o.replaceAll(p, () => r),
      bE: x0 => x0.selectionStart,
      bF: () => globalThis.document,
      bG: x0 => x0.offsetY,
      bH: (x0,x1) => x0.segment(x1),
      bI: (x0,x1,x2) => x0.bindTexture(x1,x2),
      bJ: x0 => x0.name,
      bK: (x0,x1,x2,x3) => x0.uniformBlockBinding(x1,x2,x3),
      bL: (x0,x1) => x0.depthFunc(x1),
      c: o => o,
      cB: x0 => new Int16Array(x0),
      cC: (o, start, length) => new Uint8ClampedArray(o.buffer, o.byteOffset + start, length),
      cD: s => s.trim(),
      cE: x0 => x0.selectionEnd,
      cF: (x0,x1) => x0.vibrate(x1),
      cG: x0 => x0.offsetX,
      cH: x0 => x0.index,
      cI: x0 => x0.createTexture(),
      cJ: x0 => x0.repetitionCount,
      cK: (x0,x1,x2,x3) => x0.getActiveUniformBlockParameter(x1,x2,x3),
      cL: (x0,x1,x2,x3,x4) => x0.scissor(x1,x2,x3,x4),
      d: (o, p) => o[p],
      dB: (jsArray, jsArrayOffset, wasmArray, wasmArrayOffset, length) => {
        const getValue = dartInstance.exports.$wasmI16ArrayGet;
        for (let i = 0; i < length; i++) {
          jsArray[jsArrayOffset + i] = getValue(wasmArray, wasmArrayOffset + i);
        }
      },
      dC: (o, start, length) => new Int8Array(o.buffer, o.byteOffset + start, length),
      dD: (a, s) => a.join(s),
      dE: x0 => x0.value,
      dF: (o, p) => p in o,
      dG: x0 => x0.deltaMode,
      dH: x0 => x0.next(),
      dI: (x0,x1,x2,x3,x4,x5) => x0.texStorage2D(x1,x2,x3,x4,x5),
      dJ: x0 => x0.frameCount,
      dK: (x0,x1) => x0.frontFace(x1),
      dL: (x0,x1,x2) => x0.blendEquationSeparate(x1,x2),
      e: () => globalThis,
      eB: x0 => new Uint16Array(x0),
      eC: x0 => x0.history,
      eD: (x0,x1) => x0.error(x1),
      eE: x0 => x0.selectionDirection,
      eF: x0 => x0.arrayBuffer(),
      eG: x0 => x0.deltaY,
      eH: x0 => x0.value,
      eI: (x0,x1,x2,x3) => x0.texParameteri(x1,x2,x3),
      eJ: x0 => x0.selectedTrack,
      eK: (x0,x1,x2,x3,x4) => x0.clearColor(x1,x2,x3,x4),
      eL: (x0,x1,x2,x3,x4) => x0.blendFuncSeparate(x1,x2,x3,x4),
      f: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      fB: x0 => new Int32Array(x0),
      fC: () => globalThis.window,
      fD: () => globalThis.console,
      fE: x0 => x0.selectionStart,
      fF: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof ArrayBuffer) return 1;
        if (globalThis.SharedArrayBuffer !== undefined &&
            o instanceof SharedArrayBuffer) {
          return 2;
        }
        return 3;
      },
      fG: x0 => x0.deltaX,
      fH: x0 => x0.done,
      fI: x0 => x0.createRenderbuffer(),
      fJ: x0 => x0.completed,
      fK: (x0,x1) => x0.depthMask(x1),
      fL: (x0,x1,x2) => x0.depthRange(x1,x2),
      g: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      gB: (jsArray, jsArrayOffset, wasmArray, wasmArrayOffset, length) => {
        const getValue = dartInstance.exports.$wasmI32ArrayGet;
        for (let i = 0; i < length; i++) {
          jsArray[jsArrayOffset + i] = getValue(wasmArray, wasmArrayOffset + i);
        }
      },
      gC: x0 => x0.search,
      gD: s => s.trimRight(),
      gE: x0 => x0.selectionEnd,
      gF: x0 => x0.status,
      gG: x0 => x0.wheelDeltaY,
      gH: (o, m, a) => o[m].apply(o, a),
      gI: (x0,x1,x2) => x0.bindRenderbuffer(x1,x2),
      gJ: x0 => x0.ready,
      gK: (x0,x1) => x0.clearDepth(x1),
      gL: (x0,x1,x2,x3,x4) => x0.stencilFuncSeparate(x1,x2,x3,x4),
      h: (x0,x1) => ({addView: x0,removeView: x1}),
      hB: x0 => new Uint32Array(x0),
      hC: o => {
        if (o === null || o === undefined) return 0;
        if (typeof(o) === 'string') return 1;
        return 2;
      },
      hD: (x0,x1) => x0.requestAnimationFrame(x1),
      hE: (x0,x1) => { x0.name = x1 },
      hF: (x0,x1) => x0.fetch(x1),
      hG: x0 => x0.wheelDeltaX,
      hH: x0 => x0.iterator,
      hI: (x0,x1,x2,x3,x4,x5) => x0.renderbufferStorageMultisample(x1,x2,x3,x4,x5),
      hJ: x0 => x0.tracks,
      hK: (x0,x1) => x0.stencilMask(x1),
      hL: (x0,x1,x2,x3,x4) => x0.stencilOpSeparate(x1,x2,x3,x4),
      i: (x0,x1) => x0.exec(x1),
      iB: x0 => new Float32Array(x0),
      iC: x0 => x0.location,
      iD: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      iE: (x0,x1) => { x0.placeholder = x1 },
      iF: x0 => x0.content,
      iG: x0 => x0.bottom,
      iH: () => globalThis.Symbol,
      iI: (x0,x1,x2,x3) => x0.putImageData(x1,x2,x3),
      iJ: () => globalThis.window.ImageDecoder,
      iK: (x0,x1) => x0.clearStencil(x1),
      iL: (x0,x1,x2) => x0.stencilMaskSeparate(x1,x2),
      j: x0 => x0.length,
      jB: (jsArray, jsArrayOffset, wasmArray, wasmArrayOffset, length) => {
        const getValue = dartInstance.exports.$wasmF32ArrayGet;
        for (let i = 0; i < length; i++) {
          jsArray[jsArrayOffset + i] = getValue(wasmArray, wasmArrayOffset + i);
        }
      },
      jC: x0 => x0.pathname,
      jD: x0 => x0.now(),
      jE: (x0,x1) => { x0.autocomplete = x1 },
      jF: x0 => x0.document,
      jG: x0 => x0.right,
      jH: (x0,x1) => new Intl.Segmenter(x0,x1),
      jI: x0 => x0.arrayBuffer(),
      jJ: x0 => new Blob(x0),
      jK: (x0,x1) => x0.clear(x1),
      jL: x0 => x0.transferToImageBitmap(),
      k: o => o,
      kB: x0 => new Float64Array(x0),
      kC: (x0,x1,x2,x3) => x0.replaceState(x1,x2,x3),
      kD: x0 => x0.performance,
      kE: (x0,x1) => { x0.type = x1 },
      kF: x0 => x0.language,
      kG: x0 => x0.clientY,
      kH: x0 => x0.Segmenter,
      kI: (x0,x1) => x0.transferFromImageBitmap(x1),
      kJ: (x0,x1,x2) => x0.createImageBitmap(x1,x2),
      kK: (x0,x1,x2,x3,x4) => x0.framebufferRenderbuffer(x1,x2,x3,x4),
      kL: (x0,x1) => { x0.height = x1 },
      l: o => {
        if (o === undefined || o === null) return 0;
        if (typeof o === 'number') return 1;
        return 2;
      },
      lB: (jsArray, jsArrayOffset, wasmArray, wasmArrayOffset, length) => {
        const getValue = dartInstance.exports.$wasmF64ArrayGet;
        for (let i = 0; i < length; i++) {
          jsArray[jsArrayOffset + i] = getValue(wasmArray, wasmArrayOffset + i);
        }
      },
      lC: o => {
        const proto = Object.getPrototypeOf(o);
        return proto === Object.prototype || proto === null;
      },
      lD: (x0,x1) => x0.unregister(x1),
      lE: (x0,x1) => { x0.name = x1 },
      lF: (x0,x1,x2,x3) => x0.register(x1,x2,x3),
      lG: x0 => x0.clientX,
      lH: x0 => x0.buffer,
      lI: x0 => x0.rasterEndMilliseconds,
      lJ: x0 => x0.close(),
      lK: (x0,x1) => x0.checkFramebufferStatus(x1),
      lL: x0 => x0.height,
      m: (x0,x1) => { x0.lastIndex = x1 },
      mB: x0 => new ArrayBuffer(x0),
      mC: o => Object.keys(o),
      mD: () => globalThis.window.FinalizationRegistry,
      mE: (x0,x1) => { x0.placeholder = x1 },
      mF: (x0,x1,x2,x3) => x0.addEventListener(x1,x2,x3),
      mG: x0 => x0.changedTouches,
      mH: x0 => x0.wasmMemory,
      mI: x0 => x0.rasterStartMilliseconds,
      mJ: x0 => x0.createFramebuffer(),
      mK: (x0,x1,x2,x3,x4) => x0.drawArraysInstanced(x1,x2,x3,x4),
      mL: (x0,x1) => { x0.width = x1 },
      n: (s, m) => {
        try {
          return new RegExp(s, m);
        } catch (e) {
          return String(e);
        }
      },
      nB: (x0,x1,x2) => new Uint8Array(x0,x1,x2),
      nC: o => typeof o === 'function' && o[jsWrappedDartFunctionSymbol] === true,
      nD: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      nE: (x0,x1) => { x0.scrollTop = x1 },
      nF: (x0,x1) => x0.querySelector(x1),
      nG: x0 => x0.key,
      nH: () => globalThis.window._flutter_skwasmInstance,
      nI: x0 => x0.imageBitmaps,
      nJ: (x0,x1) => x0.isEnabled(x1),
      nK: (x0,x1,x2) => x0.getAttribLocation(x1,x2),
      nL: x0 => x0.width,
      o: o => o instanceof RegExp,
      oB: (x0,x1,x2) => new DataView(x0,x1,x2),
      oC: f => f.dartFunction,
      oD: x0 => new window.FinalizationRegistry(x0),
      oE: x0 => x0.tagName,
      oF: (x0,x1) => x0.querySelectorAll(x1),
      oG: x0 => x0.identifier,
      oH: () => new TextDecoder(),
      oI: (x0,x1) => { x0.height = x1 },
      oJ: (x0,x1) => x0.disable(x1),
      oK: (x0,x1) => x0.enableVertexAttribArray(x1),
      oL: x0 => x0.debugSkipFontRetryDelay,
      p: o => o,
      pB: (o, p) => o[p],
      pC: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      pD: x0 => x0.scale,
      pE: (x0,x1,x2) => x0.setSelectionRange(x1,x2),
      pF: x0 => x0.tabIndex,
      pG: x0 => x0.touches,
      pH: (map, o, v) => map.set(o, v),
      pI: (x0,x1) => { x0.width = x1 },
      pJ: (x0,x1) => x0.useProgram(x1),
      pK: (x0,x1,x2,x3,x4,x5,x6) => x0.vertexAttribPointer(x1,x2,x3,x4,x5,x6),
      pL: x0 => x0.fontFallbackBaseUrl,
      q: o => {
        if (o === undefined || o === null) return 0;
        if (typeof o === 'boolean') return 1;
        return 2;
      },
      qB: (o) => new DataView(o.buffer, o.byteOffset, o.byteLength),
      qC: (wasmFunction,f) => finalizeWrapper(f, function(x0,x1) { return wasmFunction(f,arguments.length,x0,x1) }),
      qD: x0 => x0.visualViewport,
      qE: (x0,x1,x2) => x0.setSelectionRange(x1,x2),
      qF: x0 => x0.parentNode,
      qG: x0 => x0.pressure,
      qH: (map, o) => map.get(o),
      qI: x0 => x0.convertToBlob(),
      qJ: (x0,x1,x2) => x0.uniform1i(x1,x2),
      qK: (x0,x1) => x0.deleteVertexArray(x1),
      qL: (x0,x1,x2) => x0.insertBefore(x1,x2),
      r: x0 => x0.dotAll,
      rB: Function.prototype.call.bind(Object.getOwnPropertyDescriptor(DataView.prototype, 'byteLength').get),
      rC: (p, s, f) => p.then(s, (e) => f(e, e === undefined)),
      rD: x0 => x0.devicePixelRatio,
      rE: x0 => x0.visibilityState,
      rF: x0 => x0.clientY,
      rG: x0 => x0.tiltY,
      rH: () => new WeakMap(),
      rI: (x0,x1,x2) => new ImageData(x0,x1,x2),
      rJ: (x0,x1,x2) => x0.bindFramebuffer(x1,x2),
      rK: (x0,x1,x2,x3,x4,x5) => x0.vertexAttribIPointer(x1,x2,x3,x4,x5),
      rL: x0 => x0.id,
      s: x0 => x0.unicode,
      sB: Function.prototype.call.bind(DataView.prototype.setFloat64),
      sC: (o, i) => o[i],
      sD: (d, digits) => d.toFixed(digits),
      sE: x0 => x0.hasFocus(),
      sF: x0 => x0.clientX,
      sG: x0 => x0.tiltX,
      sH: (a, i) => a.splice(i, 1),
      sI: (x0,x1) => x0.getContext(x1),
      sJ: (x0,x1,x2,x3,x4,x5) => x0.framebufferTexture2D(x1,x2,x3,x4,x5),
      sK: (x0,x1,x2) => x0.vertexAttribDivisor(x1,x2),
      sL: x0 => x0.offsetHeight,
      t: x0 => x0.ignoreCase,
      tB: o => o.byteOffset,
      tC: o => o.length,
      tD: x0 => x0.maxHeight,
      tE: x0 => x0.relatedTarget,
      tF: x0 => x0.shiftKey,
      tG: x0 => x0.pointerType,
      tH: a => a.pop(),
      tI: (x0,x1) => new OffscreenCanvas(x0,x1),
      tJ: (x0,x1,x2,x3,x4) => x0.viewport(x1,x2,x3,x4),
      tK: x0 => x0.pause(),
      tL: x0 => x0.offsetWidth,
      u: x0 => x0.multiline,
      uB: o => o.buffer,
      uC: o => {
        if (o === undefined) return 1;
        var type = typeof o;
        if (type === 'boolean') return 2;
        if (type === 'number') return 3;
        if (type === 'string') return 4;
        if (o instanceof Array) return 5;
        if (ArrayBuffer.isView(o)) {
          if (o instanceof Int8Array) return 6;
          if (o instanceof Uint8Array) return 7;
          if (o instanceof Uint8ClampedArray) return 8;
          if (o instanceof Int16Array) return 9;
          if (o instanceof Uint16Array) return 10;
          if (o instanceof Int32Array) return 11;
          if (o instanceof Uint32Array) return 12;
          if (o instanceof Float32Array) return 13;
          if (o instanceof Float64Array) return 14;
          if (o instanceof DataView) return 15;
        }
        if (o instanceof ArrayBuffer) return 16;
        // Feature check for `SharedArrayBuffer` before doing a type-check.
        if (globalThis.SharedArrayBuffer !== undefined &&
            o instanceof SharedArrayBuffer) {
            return 17;
        }
        if (o instanceof Promise) return 18;
        return 19;
      },
      uD: x0 => x0.maxWidth,
      uE: s => {
        if (/[[\]{}()*+?.\\^$|]/.test(s)) {
            s = s.replace(/[[\]{}()*+?.\\^$|]/g, '\\$&');
        }
        return s;
      },
      uF: x0 => x0.disconnect(),
      uG: x0 => x0.pointerId,
      uH: x0 => new WeakRef(x0),
      uI: x0 => x0.allocationSize(),
      uJ: (x0,x1,x2,x3) => x0.drawArrays(x1,x2,x3),
      uK: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      uL: x0 => x0.stopPropagation(),
      v: (string, token) => string.split(token),
      vB: (b, o) => new DataView(b, o),
      vC: x0 => x0.state,
      vD: x0 => x0.minHeight,
      vE: x0 => x0.keyCode,
      vF: x0 => new Intl.Locale(x0),
      vG: x0 => x0.getCoalescedEvents(),
      vH: x0 => x0.deref(),
      vI: (x0,x1) => x0.copyTo(x1),
      vJ: (x0,x1,x2,x3,x4,x5,x6,x7,x8) => x0.copyTexSubImage2D(x1,x2,x3,x4,x5,x6,x7,x8),
      vK: x0 => x0.play(),
      vL: x0 => x0.disabled,
      w: o => o instanceof Array,
      wB: (b, o, l) => new DataView(b, o, l),
      wC: x0 => x0.hash,
      wD: x0 => x0.minWidth,
      wE: (x0,x1) => x0.scrollIntoView(x1),
      wF: x0 => x0.region,
      wG: x0 => x0.blur(),
      wH: () => globalThis.WeakRef,
      wI: (x0,x1) => { x0.height = x1 },
      wJ: (x0,x1) => x0.deleteFramebuffer(x1),
      wK: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      wL: (x0,x1) => { x0.min = x1 },
      x: (a, i) => a[i],
      xB: Function.prototype.call.bind(DataView.prototype.getUint8),
      xC: (x0,x1,x2) => x0.removeEventListener(x1,x2),
      xD: x0 => x0.height,
      xE: x0 => x0.multiViewEnabled,
      xF: x0 => x0.script,
      xG: x0 => x0.button,
      xH: (o, offsetInBytes, lengthInBytes) => {
        var dst = new ArrayBuffer(lengthInBytes);
        new Uint8Array(dst).set(new Uint8Array(o, offsetInBytes, lengthInBytes));
        return new DataView(dst);
      },
      xI: (x0,x1) => { x0.width = x1 },
      xJ: (x0,x1) => x0.deleteTexture(x1),
      xK: (x0,x1,x2) => x0.addEventListener(x1,x2),
      xL: (x0,x1) => { x0.max = x1 },
      y: a => a.length,
      yB: Function.prototype.call.bind(DataView.prototype.setUint8),
      yC: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      yD: x0 => x0.width,
      yE: x0 => x0.parent,
      yF: x0 => x0.language,
      yG: (x0,x1) => x0.prepend(x1),
      yH: (a, s, e) => a.slice(s, e),
      yI: (x0,x1) => x0.toDataURL(x1),
      yJ: (x0,x1) => x0.enable(x1),
      yK: (x0,x1,x2) => x0.removeEventListener(x1,x2),
      yL: (x0,x1) => { x0.disabled = x1 },
      z: (string, times) => string.repeat(times),
      zB: Function.prototype.call.bind(DataView.prototype.getFloat64),
      zC: x0 => x0.state,
      zD: x0 => x0.screen,
      zE: (x0,x1) => x0.replaceWith(x1),
      zF: x0 => x0.languages,
      zG: x0 => x0.innerHeight,
      zH: x0 => x0.pop(),
      zI: (x0,x1,x2,x3) => x0.drawImage(x1,x2,x3),
      zJ: x0 => x0.createProgram(),
      zK: (x0,x1) => { x0.onended = x1 },
      zL: (x0,x1) => { x0.scrollLeft = x1 },

    };

    const baseImports = {
      _: dart2wasm,
      Math: Math,
      Date: Date,
      Object: Object,
      Array: Array,
      Reflect: Reflect,
      WebAssembly: {
        JSTag: WebAssembly.JSTag,
      },
      "": new Proxy({}, { get(_, prop) { return prop; } }),

    };

    

    dartInstance = await WebAssembly.instantiate(this.module, {
      ...baseImports,
      ...additionalImports,
      
    });

    return new InstantiatedApp(this, dartInstance);
  }
}

class InstantiatedApp {
  constructor(compiledApp, instantiatedModule) {
    this.compiledApp = compiledApp;
    this.instantiatedModule = instantiatedModule;
  }

  // Call the main function with the given arguments.
  invokeMain(...args) {
    this.instantiatedModule.exports.$invokeMain(args);
  }
}
