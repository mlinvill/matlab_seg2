% SEG-2 toolkit smoke test.
% Run from project root:
%   addpath(genpath(pwd));
%   tests/seg2_smoke_test

rootDir = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(rootDir));

rng(7);
dt = 0.001;
nSamples = 512;
nTraces = 5;

t = (0:nSamples - 1).' * dt;
base = sin(2 * pi * 12 * t);
data = zeros(nSamples, nTraces);
for i = 1:nTraces
    data(:, i) = base .* (1 + 0.2 * i) + 0.01 * randn(nSamples, 1);
end

traceHeaders = cell(1, nTraces);
for i = 1:nTraces
    traceHeaders{i} = { ...
        'CHANNEL_NUMBER', i; ...
        'SAMPLE_INTERVAL', dt; ...
        'STACK', 1};
end

fileHeaders = { ...
    'PROJECT', 'SEG2_SMOKE'; ...
    'LINE_ID', 'L001'; ...
    'NOTE', {'roundtrip', 'smoke test'}};

s = seg2.fromMatrix(data, ...
    'DataFormatCode', 4, ...
    'SampleInterval', dt, ...
    'TraceHeaders', traceHeaders, ...
    'FileHeaders', fileHeaders);

outfile = fullfile(tempdir, sprintf('seg2_smoke_%d.seg2', round(now * 1e7)));
seg2.write(outfile, s);

i = seg2.info(outfile);
assert(i.numTraces == uint16(nTraces), 'Trace count mismatch in seg2.info output.');
assert(isfield(i, 'fileSizeBytes') && i.fileSizeBytes > 0, ...
    'Expected fileSizeBytes metadata in seg2.info output.');

r = seg2.read(outfile);
[matrix, meta] = seg2.toMatrix(r);
sampleIntervalFromStruct = seg2.getHeaderValue( ...
    r.traces(1).headers, 'sample_interval', NaN, 'Numeric', true);

assert(meta.numTraces == nTraces, 'Trace count mismatch in matrix metadata.');
assert(all(meta.sampleCounts == nSamples), 'Sample count mismatch.');
assert(max(abs(matrix(:) - data(:))) < 1e-5, 'Round-trip mismatch exceeds tolerance.');
assert(abs(sampleIntervalFromStruct - dt) < 1e-12, ...
    'Case-insensitive scalar-struct header lookup failed.');

fprintf('SEG-2 smoke test passed: %s\n', outfile);
