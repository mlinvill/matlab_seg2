% SEG-2 comprehensive API test suite.
% Run from project root:
%   addpath(genpath(pwd));
%   tests/seg2_api_test

rootDir = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(rootDir));

rng(11);

tests = { ...
    @testVersion, ...
    @testReadWriteAcrossFormats, ...
    @testBigEndianAndTerminators, ...
    @testReadInfoAndTraceSelection, ...
    @testHeaderInputVariantsAndStructWrite, ...
    @testToMatrixPaddingAndSelectTraces, ...
    @testGetHeaderValueModes};

nFail = 0;
for k = 1:numel(tests)
    fn = tests{k};
    name = func2str(fn);
    try
        feval(fn);
        fprintf('[PASS] %s\n', name);
    catch ME
        nFail = nFail + 1;
        fprintf('[FAIL] %s\n', name);
        fprintf('%s\n', getReport(ME, 'extended', 'hyperlinks', 'off'));
    end
end

if nFail > 0
    error('seg2:tests:failed', 'seg2_api_test encountered %d failing test(s).', nFail);
end

fprintf('SEG-2 comprehensive API test suite passed.\n');

function testVersion()
v = seg2.version();
assert((ischar(v) && isrow(v)) || (isstring(v) && isscalar(v)), ...
    'seg2.version must return text.');
v = char(v);
assert(~isempty(regexp(v, '^\d+\.\d+\.\d+$', 'once')), ...
    'seg2.version must follow semantic-style version text (e.g., 0.1.0).');
end

function testReadWriteAcrossFormats()
data = reshape(-120:119, 40, 6);
dt = 0.002;
formats = [1 2 4 5];

for i = 1:numel(formats)
    fmt = formats(i);
    f = localTempSeg2File(sprintf('fmt_%d', fmt));
    c = onCleanup(@() localDeleteIfExists(f)); %#ok<NASGU>

    seg2.write(f, data, 'DataFormatCode', fmt, 'SampleInterval', dt);
    r = seg2.read(f);
    [m, meta] = seg2.toMatrix(r);

    assert(isequal(size(m), size(data)), 'Round-trip matrix size mismatch.');
    assert(all(meta.sampleCounts == size(data, 1)), 'Sample counts mismatch.');
    assert(all(double(meta.dataFormatCodes) == fmt), 'Data format code mismatch.');

    if fmt == 4
        assert(max(abs(m(:) - data(:))) < 1e-4, ...
            'Float32 round-trip error exceeds tolerance.');
    else
        assert(max(abs(m(:) - data(:))) == 0, ...
            'Expected exact round-trip for this format.');
    end
end

% Format 3 success path (sample count divisible by 4).
dataFmt3 = reshape(1:80, 40, 2);
f3 = localTempSeg2File('fmt_3_ok');
c3 = onCleanup(@() localDeleteIfExists(f3)); %#ok<NASGU>
seg2.write(f3, dataFmt3, 'DataFormatCode', 3, 'SampleInterval', dt);
r3 = seg2.read(f3);
[m3, meta3] = seg2.toMatrix(r3);
assert(isequal(size(m3), size(dataFmt3)), 'Format 3 size mismatch.');
assert(all(isfinite(m3(:))), 'Format 3 decoded data must be finite.');
assert(all(double(meta3.dataFormatCodes) == 3), 'Format 3 code mismatch.');

% Format 3 error path (sample count NOT divisible by 4).
bad = randn(10, 2);  % 10 samples => not divisible by 4
fBad = localTempSeg2File('fmt_3_bad');
cBad = onCleanup(@() localDeleteIfExists(fBad)); %#ok<NASGU>
localAssertThrows(@() seg2.write(fBad, bad, 'DataFormatCode', 3), ...
    'seg2:write:invalidSampleCount20bit');
end

function testBigEndianAndTerminators()
t = (0:127).' * 0.001;
data = [sin(2*pi*10*t), cos(2*pi*7*t)];

fileHeaders = { ...
    'PROJECT', 'ENDIAN_TEST'; ...
    'NOTE', {'line1', 'line2'}};

f = localTempSeg2File('big_endian');
c = onCleanup(@() localDeleteIfExists(f)); %#ok<NASGU>

seg2.write(f, data, ...
    'DataFormatCode', 4, ...
    'ByteOrder', 'big', ...
    'StringTerminator', uint8([0 0]), ...
    'LineTerminator', uint8(10), ...
    'FileHeaders', fileHeaders);

r = seg2.read(f);
assert(strcmp(r.byteOrder, 'big'), 'Expected big-endian file.');
assert(isequal(r.stringTerminator, uint8([0 0])), 'String terminator mismatch.');
assert(isequal(r.lineTerminator, uint8(10)), 'Line terminator mismatch.');

noteValue = seg2.getHeaderValue(r.fileHeaderPairs, 'NOTE', []);
assert(iscell(noteValue) && numel(noteValue) >= 2, ...
    'Expected NOTE to round-trip as multiline cell value.');
end

function testReadInfoAndTraceSelection()
data = reshape(1:500, 100, 5);
f = localTempSeg2File('read_info_trace_select');
c = onCleanup(@() localDeleteIfExists(f)); %#ok<NASGU>

seg2.write(f, data, 'DataFormatCode', 5, 'SampleInterval', 0.001);

i = seg2.info(f);
assert(i.numTraces == 5, 'info(): numTraces mismatch.');
assert(all(arrayfun(@(x) isempty(x.data), i.traces)), ...
    'info(): trace data should be empty.');

rNum = seg2.read(f, 'TraceIndices', [2 4]);
assert(numel(rNum.traces) == 2, 'Numeric TraceIndices selection mismatch.');
assert(isequal([rNum.traces.index], [2 4]), 'Numeric trace indices mismatch.');

mask = false(1, 5);
mask([1 3 5]) = true;
rMask = seg2.read(f, 'TraceIndices', mask);
assert(numel(rMask.traces) == 3, 'Logical TraceIndices selection mismatch.');
assert(isequal([rMask.traces.index], [1 3 5]), 'Logical trace indices mismatch.');

localAssertThrows(@() seg2.read(f, 'TraceIndices', [0 1]), 'seg2:read:invalidTraceIndices');
localAssertThrows(@() seg2.read(f, 'TraceIndices', true(1, 4)), 'seg2:read:invalidTraceMask');
end

function testHeaderInputVariantsAndStructWrite()
data = reshape(1:360, 120, 3);

% Scalar struct trace headers + scalar struct file headers.
traceHeaderScalar = struct('RECEIVER_LOCATION', 12.5, 'GAIN_CODE', 3);
fileHeaderScalar = struct('PROJECT', 'HEADER_SCALAR');
s1 = seg2.fromMatrix(data, ...
    'DataFormatCode', 5, ...
    'SampleInterval', 0.004, ...
    'TraceHeaders', traceHeaderScalar, ...
    'FileHeaders', fileHeaderScalar);
f1 = localTempSeg2File('hdr_scalar');
c1 = onCleanup(@() localDeleteIfExists(f1)); %#ok<NASGU>
seg2.write(f1, s1);
r1 = seg2.read(f1);
rx = seg2.getHeaderValue(r1.traces(1).headerPairs, 'RECEIVER_LOCATION', NaN, 'Numeric', true);
assert(abs(rx - 12.5) < 1e-12, 'Scalar trace header did not round-trip.');
assert(strcmp(seg2.getHeaderValue(r1.fileHeaderPairs, 'PROJECT', ''), 'HEADER_SCALAR'), ...
    'Scalar file header did not round-trip.');

% Struct array trace headers + containers.Map file headers.
traceHeaderArray = repmat(struct('CHANNEL_NUMBER', 0, 'STACK', 1), 1, 3);
for k = 1:3
    traceHeaderArray(k).CHANNEL_NUMBER = k;
end
fileHeaderMap = containers.Map({'PROJECT', 'LINE_ID'}, {'MAP_HEADER', 'L100'});
s2 = seg2.fromMatrix(data, ...
    'DataFormatCode', 4, ...
    'TraceHeaders', traceHeaderArray, ...
    'FileHeaders', fileHeaderMap);
f2 = localTempSeg2File('hdr_map');
c2 = onCleanup(@() localDeleteIfExists(f2)); %#ok<NASGU>
seg2.write(f2, s2);
r2 = seg2.read(f2, 'ReadData', false);
assert(strcmp(seg2.getHeaderValue(r2.fileHeaderPairs, 'PROJECT', ''), 'MAP_HEADER'), ...
    'Map-based file header did not round-trip.');
for k = 1:3
    ch = seg2.getHeaderValue(r2.traces(k).headerPairs, 'CHANNEL_NUMBER', NaN, 'Numeric', true);
    assert(ch == k, 'Struct-array trace headers did not round-trip.');
end

% Per-trace cell array headers with multiline NOTE.
traceHeaderCells = cell(1, 3);
for k = 1:3
    traceHeaderCells{k} = { ...
        'CHANNEL_NUMBER', k; ...
        'NOTE', {'trace-note-a', 'trace-note-b'}};
end
s3 = seg2.fromMatrix(data, ...
    'DataFormatCode', 5, ...
    'TraceHeaders', traceHeaderCells, ...
    'FileHeaders', {'PROJECT', 'CELL_HEADERS'});
f3 = localTempSeg2File('hdr_cells');
c3 = onCleanup(@() localDeleteIfExists(f3)); %#ok<NASGU>
seg2.write(f3, s3);
r3 = seg2.read(f3);
noteVal = seg2.getHeaderValue(r3.traces(1).headerPairs, 'NOTE', []);
assert(iscell(noteVal) && numel(noteVal) >= 2, 'Cell NOTE header did not round-trip.');
end

function testToMatrixPaddingAndSelectTraces()
data = reshape(1:240, 80, 3);
s = seg2.fromMatrix(data, 'DataFormatCode', 5, 'SampleInterval', 0.001);
s.traces(2).data = s.traces(2).data(1:55);  % create variable-length traces

f = localTempSeg2File('pad_select');
c = onCleanup(@() localDeleteIfExists(f)); %#ok<NASGU>
seg2.write(f, s);
r = seg2.read(f);

[m, meta] = seg2.toMatrix(r, 'PadValue', -999);
assert(isequal(size(m), [80 3]), 'toMatrix padded size mismatch.');
assert(meta.hasUnequalLengthTraces, 'Expected unequal-length trace flag.');
assert(all(m(56:end, 2) == -999), 'PadValue was not applied to short trace.');

selNum = seg2.selectTraces(r, [1 3]);
assert(numel(selNum.traces) == 2 && selNum.numTraces == 2, ...
    'Numeric selectTraces output mismatch.');

mask = [true false true];
selMask = seg2.selectTraces(r, mask);
assert(numel(selMask.traces) == 2, 'Logical selectTraces output mismatch.');
localAssertThrows(@() seg2.selectTraces(r, [1 4]), 'seg2:selectTraces:outOfRange');
end

function testGetHeaderValueModes()
pairs = struct( ...
    'Key', {'SAMPLE_INTERVAL', 'NOTE'}, ...
    'Value', {'0.002', {'line1', 'line2'}});

v1 = seg2.getHeaderValue(pairs, 'sample_interval', NaN, 'Numeric', true);
assert(abs(v1 - 0.002) < 1e-12, 'Key/value Numeric lookup failed.');

vDefault = seg2.getHeaderValue(pairs, 'DOES_NOT_EXIST', 42);
assert(vDefault == 42, 'Default value should be returned for missing key.');

s = struct('SAMPLE_INTERVAL', '0.004', 'Channel_Number', 7);
v2 = seg2.getHeaderValue(s, 'sample_interval', NaN, 'Numeric', true);
assert(abs(v2 - 0.004) < 1e-12, 'Scalar-struct case-insensitive lookup failed.');

v3 = seg2.getHeaderValue(s, 'sample_interval', 99, 'CaseSensitive', true, 'Numeric', true);
assert(v3 == 99, 'Case-sensitive lookup should not match different case.');

v4 = seg2.getHeaderValue(pairs, 'NOTE', NaN, 'Numeric', true);
assert(isnan(v4), 'Non-scalar NOTE value with Numeric=true should become NaN.');

localAssertThrows(@() seg2.getHeaderValue(42, 'A', []), 'seg2:getHeaderValue:invalidHeaders');
end

function localAssertThrows(fn, expectedIdentifier)
didThrow = false;
try
    fn();
catch ME
    didThrow = true;
    if nargin > 1 && ~isempty(expectedIdentifier)
        assert(strcmp(ME.identifier, expectedIdentifier), ...
            'Expected error ID "%s", got "%s".', expectedIdentifier, ME.identifier);
    end
end
assert(didThrow, 'Expected function to throw, but it completed successfully.');
end

function f = localTempSeg2File(prefix)
f = fullfile(tempdir, sprintf('%s_%d_%d.seg2', prefix, round(now * 1e7), randi(1e6)));
end

function localDeleteIfExists(pathStr)
if exist(pathStr, 'file') == 2
    delete(pathStr);
end
end
