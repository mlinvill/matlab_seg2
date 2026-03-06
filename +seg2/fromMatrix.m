function out = fromMatrix(data, varargin)
%SEG2.FROMMATRIX Create a SEG-2 struct from a numeric matrix.
%   S = SEG2.FROMMATRIX(DATA) converts DATA (samples x traces) into a
%   struct consumable by SEG2.WRITE.

validateattributes(data, {'numeric'}, {'2d', 'nonempty'}, mfilename, 'data', 1);
data = double(data);

p = inputParser;
p.FunctionName = 'seg2.fromMatrix';
addParameter(p, 'DataFormatCode', uint8(4), @(x) isnumeric(x) && isscalar(x));
addParameter(p, 'FileHeaders', [], @(x) true);
addParameter(p, 'TraceHeaders', [], @(x) true);
addParameter(p, 'SampleInterval', [], @(x) isempty(x) || (isnumeric(x) && isscalar(x)));
addParameter(p, 'ByteOrder', 'little', @(x) ischar(x) || isstring(x));
addParameter(p, 'StringTerminator', uint8(0), @(x) isnumeric(x) && numel(x) >= 1 && numel(x) <= 2);
addParameter(p, 'LineTerminator', uint8([13 10]), @(x) isnumeric(x) && numel(x) >= 1 && numel(x) <= 2);
parse(p, varargin{:});
opts = p.Results;

nTraces = size(data, 2);
fmtCode = uint8(opts.DataFormatCode);
if ~ismember(double(fmtCode), [1 2 3 4 5])
    error('seg2:fromMatrix:invalidFormatCode', ...
        'DataFormatCode must be one of [1 2 3 4 5].');
end

traceHeadersIn = opts.TraceHeaders;
traceHeaderPairs = cell(1, nTraces);
for i = 1:nTraces
    if isempty(traceHeadersIn)
        pairs = struct('Key', {}, 'Value', {});
    elseif iscell(traceHeadersIn) && numel(traceHeadersIn) == nTraces
        pairs = normalizeStringPairs(traceHeadersIn{i});
    elseif isstruct(traceHeadersIn) && numel(traceHeadersIn) == nTraces
        pairs = normalizeStringPairs(traceHeadersIn(i));
    elseif isstruct(traceHeadersIn) && isscalar(traceHeadersIn)
        pairs = normalizeStringPairs(traceHeadersIn);
    else
        error('seg2:fromMatrix:invalidTraceHeaders', ...
            ['TraceHeaders must be empty, a scalar struct, a struct array ', ...
             'with one element per trace, or a cell array with one element per trace.']);
    end

    if ~isempty(opts.SampleInterval) && ~localHasKey(pairs, 'SAMPLE_INTERVAL')
        pairs(end + 1) = struct('Key', 'SAMPLE_INTERVAL', 'Value', opts.SampleInterval); %#ok<AGROW>
    end

    traceHeaderPairs{i} = pairs;
end

traces = repmat(struct( ...
    'index', 0, ...
    'headerPairs', struct('Key', {}, 'Value', {}), ...
    'headers', struct(), ...
    'dataFormatCode', uint8(0), ...
    'data', []), 1, nTraces);

for i = 1:nTraces
    traces(i).index = i;
    traces(i).headerPairs = traceHeaderPairs{i};
    traces(i).headers = pairsToStruct(traceHeaderPairs{i});
    traces(i).dataFormatCode = fmtCode;
    traces(i).data = data(:, i);
end

byteOrder = localNormalizeByteOrder(opts.ByteOrder);
fileHeaderPairs = normalizeStringPairs(opts.FileHeaders);

out = struct( ...
    'fileName', '', ...
    'byteOrder', byteOrder, ...
    'revision', uint16(1), ...
    'stringTerminator', uint8(opts.StringTerminator(:)).', ...
    'lineTerminator', uint8(opts.LineTerminator(:)).', ...
    'fileHeaderPairs', fileHeaderPairs, ...
    'fileHeaders', pairsToStruct(fileHeaderPairs), ...
    'traces', traces);
end

function tf = localHasKey(headerPairs, key)
tf = false;
for i = 1:numel(headerPairs)
    if strcmpi(headerPairs(i).Key, key)
        tf = true;
        return;
    end
end
end

function byteOrder = localNormalizeByteOrder(byteOrderIn)
if isstring(byteOrderIn)
    byteOrderIn = char(byteOrderIn);
end
byteOrderIn = lower(strtrim(byteOrderIn));
if startsWith(byteOrderIn, 'l')
    byteOrder = 'little';
elseif startsWith(byteOrderIn, 'b')
    byteOrder = 'big';
else
    error('seg2:fromMatrix:invalidByteOrder', ...
        'ByteOrder must start with ''little'' or ''big''.');
end
end
