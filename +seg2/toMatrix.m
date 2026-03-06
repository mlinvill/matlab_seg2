function [data, meta] = toMatrix(seg2Struct, varargin)
%SEG2.TOMATRIX Convert SEG-2 trace data to a matrix.
%   D = SEG2.TOMATRIX(S) returns a matrix with one column per trace. Traces
%   shorter than the maximum trace length are padded with NaN by default.
%
%   [D, META] = SEG2.TOMATRIX(...) also returns metadata such as sample
%   counts and per-trace format codes.

if ~isstruct(seg2Struct) || ~isfield(seg2Struct, 'traces')
    error('seg2:toMatrix:invalidInput', ...
        'Input must be a struct produced by seg2.read / seg2.fromMatrix.');
end

p = inputParser;
p.FunctionName = 'seg2.toMatrix';
addParameter(p, 'PadValue', NaN, @(x) isnumeric(x) && isscalar(x));
parse(p, varargin{:});
padValue = double(p.Results.PadValue);

traces = seg2Struct.traces;
nTraces = numel(traces);

sampleCounts = zeros(1, nTraces);
dataFormatCodes = zeros(1, nTraces, 'uint8');
for i = 1:nTraces
    if ~isfield(traces(i), 'data')
        error('seg2:toMatrix:missingData', ...
            'Trace %d does not contain data. Did you read with ''ReadData'', false?', i);
    end
    sampleCounts(i) = numel(traces(i).data);
    if isfield(traces(i), 'dataFormatCode')
        dataFormatCodes(i) = uint8(traces(i).dataFormatCode);
    else
        dataFormatCodes(i) = uint8(0);
    end
end

maxSamples = max(sampleCounts);
data = padValue * ones(maxSamples, nTraces);
for i = 1:nTraces
    traceData = double(traces(i).data(:));
    data(1:numel(traceData), i) = traceData;
end

sampleIntervals = NaN(1, nTraces);
for i = 1:nTraces
    if isfield(traces(i), 'headerPairs')
        val = seg2.getHeaderValue(traces(i).headerPairs, 'SAMPLE_INTERVAL', NaN, 'Numeric', true);
        sampleIntervals(i) = double(val);
    end
end

meta = struct( ...
    'numTraces', nTraces, ...
    'sampleCounts', sampleCounts, ...
    'maxSamples', maxSamples, ...
    'dataFormatCodes', dataFormatCodes, ...
    'sampleIntervals', sampleIntervals, ...
    'hasUnequalLengthTraces', any(sampleCounts ~= maxSamples));
end
