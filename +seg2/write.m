function write(filename, dataOrStruct, varargin)
%SEG2.WRITE Write SEG-2 data to disk.
%   SEG2.WRITE(FILENAME, S) writes a SEG-2 struct compatible with SEG2.READ.
%
%   SEG2.WRITE(FILENAME, DATA, ...) writes a numeric matrix (samples x traces)
%   after converting it with SEG2.FROMMATRIX.
%
%   Name-value options:
%     'ByteOrder'        - 'little' (default) or 'big'
%     'DataFormatCode'   - 1,2,3,4,5 (default 4)
%     'FileHeaders'      - file-level header pairs / struct / map
%     'TraceHeaders'     - per-trace header definitions
%     'SampleInterval'   - optional SAMPLE_INTERVAL value for each trace
%     'StringTerminator' - uint8 scalar/vector (default uint8(0))
%     'LineTerminator'   - uint8 scalar/vector (default uint8([13 10]))
%     'Revision'         - uint16 revision number (default 1)

validateattributes(filename, {'char', 'string'}, {'scalartext'}, mfilename, 'filename', 1);
filename = char(filename);

p = inputParser;
p.FunctionName = 'seg2.write';
addParameter(p, 'ByteOrder', '', @(x) ischar(x) || isstring(x));
addParameter(p, 'DataFormatCode', uint8(4), @(x) isnumeric(x) && isscalar(x));
addParameter(p, 'FileHeaders', [], @(x) true);
addParameter(p, 'TraceHeaders', [], @(x) true);
addParameter(p, 'SampleInterval', [], @(x) isempty(x) || (isnumeric(x) && isscalar(x)));
addParameter(p, 'StringTerminator', uint8(0), @(x) isnumeric(x) && numel(x) >= 1 && numel(x) <= 2);
addParameter(p, 'LineTerminator', uint8([13 10]), @(x) isnumeric(x) && numel(x) >= 1 && numel(x) <= 2);
addParameter(p, 'Revision', uint16(1), @(x) isnumeric(x) && isscalar(x));
parse(p, varargin{:});

opts = p.Results;
usingDefaults = p.UsingDefaults;
opts.StringTerminator = uint8(opts.StringTerminator(:)).';
opts.LineTerminator = uint8(opts.LineTerminator(:)).';

if isnumeric(dataOrStruct)
    if isempty(opts.ByteOrder)
        matrixByteOrder = 'little';
    else
        matrixByteOrder = opts.ByteOrder;
    end
    seg2Struct = seg2.fromMatrix(dataOrStruct, ...
        'DataFormatCode', uint8(opts.DataFormatCode), ...
        'FileHeaders', opts.FileHeaders, ...
        'TraceHeaders', opts.TraceHeaders, ...
        'SampleInterval', opts.SampleInterval, ...
        'ByteOrder', matrixByteOrder, ...
        'StringTerminator', opts.StringTerminator, ...
        'LineTerminator', opts.LineTerminator);
elseif isstruct(dataOrStruct)
    seg2Struct = dataOrStruct;
else
    error('seg2:write:invalidInput', ...
        'Second argument must be either numeric data or a SEG-2 struct.');
end

if isempty(opts.ByteOrder)
    if isfield(seg2Struct, 'byteOrder')
        byteOrder = localNormalizeByteOrder(seg2Struct.byteOrder);
    else
        byteOrder = 'little';
    end
else
    byteOrder = localNormalizeByteOrder(opts.ByteOrder);
end

if isfield(seg2Struct, 'revision')
    revision = uint16(seg2Struct.revision);
else
    revision = uint16(opts.Revision);
end

if isfield(seg2Struct, 'stringTerminator')
    stringTerminator = uint8(seg2Struct.stringTerminator(:)).';
else
    stringTerminator = opts.StringTerminator;
end
if isfield(seg2Struct, 'lineTerminator')
    lineTerminator = uint8(seg2Struct.lineTerminator(:)).';
else
    lineTerminator = opts.LineTerminator;
end
if ~ismember('StringTerminator', usingDefaults)
    stringTerminator = opts.StringTerminator;
end
if ~ismember('LineTerminator', usingDefaults)
    lineTerminator = opts.LineTerminator;
end

if numel(stringTerminator) < 1 || numel(stringTerminator) > 2
    error('seg2:write:invalidStringTerminator', ...
        'StringTerminator must be 1 or 2 bytes.');
end
if numel(lineTerminator) < 1 || numel(lineTerminator) > 2
    error('seg2:write:invalidLineTerminator', ...
        'LineTerminator must be 1 or 2 bytes.');
end

if ~isempty(opts.FileHeaders)
    fileHeaderPairs = normalizeStringPairs(opts.FileHeaders);
elseif isfield(seg2Struct, 'fileHeaderPairs')
    fileHeaderPairs = normalizeStringPairs(seg2Struct.fileHeaderPairs);
elseif isfield(seg2Struct, 'fileHeaders')
    fileHeaderPairs = normalizeStringPairs(seg2Struct.fileHeaders);
else
    fileHeaderPairs = struct('Key', {}, 'Value', {});
end

if ~isfield(seg2Struct, 'traces') || isempty(seg2Struct.traces)
    error('seg2:write:noTraces', ...
        'SEG-2 struct must contain a non-empty ''traces'' field.');
end

tracesIn = seg2Struct.traces;
nTraces = numel(tracesIn);
if nTraces < 1 || nTraces > 16383
    error('seg2:write:invalidTraceCount', ...
        'SEG-2 trace count must be in the range [1, 16383].');
end
traceHeaderPairsByTrace = cell(1, nTraces);
traceDescriptorSize = zeros(1, nTraces, 'uint16');
traceDescriptorPad = zeros(1, nTraces, 'uint16');
traceDataSize = zeros(1, nTraces, 'uint32');
traceDataPad = zeros(1, nTraces, 'uint32');
traceSampleCount = zeros(1, nTraces, 'uint32');
traceFormatCode = zeros(1, nTraces, 'uint8');

for i = 1:nTraces
    tr = tracesIn(i);
    trData = localExtractTraceData(tr, i);

    fmtCode = localResolveFormatCode(tr, seg2Struct, opts.DataFormatCode, i);
    traceFormatCode(i) = fmtCode;

    traceHeaderPairs = localResolveTraceHeaders(tr, opts.SampleInterval);
    traceHeaderPairsByTrace{i} = traceHeaderPairs;

    traceSampleCount(i) = uint32(numel(trData));

    descriptorPayload = encodeStringSection( ...
        traceHeaderPairs, stringTerminator, lineTerminator, byteOrder);
    descriptorSize = uint16(align4(32 + numel(descriptorPayload)));
    descriptorPad = uint16(double(descriptorSize) - 32 - numel(descriptorPayload));
    payloadBytes = localExpectedPayloadBytes(traceSampleCount(i), fmtCode, i);
    dataSize = uint32(align4(double(payloadBytes)));
    dataPad = uint32(double(dataSize) - double(payloadBytes));
    traceDescriptorSize(i) = descriptorSize;
    traceDescriptorPad(i) = descriptorPad;
    traceDataSize(i) = dataSize;
    traceDataPad(i) = dataPad;
end

tracePointerSubBlockSize = uint16(4 * nTraces);
fileHeaderPayload = encodeStringSection( ...
    fileHeaderPairs, stringTerminator, lineTerminator, byteOrder);
fileDescriptorBytes = 32 + double(tracePointerSubBlockSize) + numel(fileHeaderPayload);
fileHeaderPad = align4(fileDescriptorBytes) - fileDescriptorBytes;
fileBlockSize = fileDescriptorBytes + fileHeaderPad;

tracePointers = zeros(1, nTraces, 'uint32');
nextOffset = uint32(fileBlockSize);
for i = 1:nTraces
    tracePointers(i) = nextOffset;
    nextOffset = nextOffset + uint32(traceDescriptorSize(i)) + traceDataSize(i);
end

machineFormat = byteOrderMachineFormat(byteOrder);
fid = fopen(filename, 'w', machineFormat);
if fid < 0
    error('seg2:write:openFailed', 'Could not open file for writing: %s', filename);
end
cleanup = onCleanup(@() fclose(fid)); %#ok<NASGU>

fwrite(fid, uint16(hex2dec('3A55')), 'uint16');
fwrite(fid, uint16(revision), 'uint16');
fwrite(fid, tracePointerSubBlockSize, 'uint16');
fwrite(fid, uint16(nTraces), 'uint16');

fwrite(fid, uint8(numel(stringTerminator)), 'uint8');
st = zeros(1, 2, 'uint8');
st(1:numel(stringTerminator)) = stringTerminator;
fwrite(fid, st, 'uint8');

fwrite(fid, uint8(numel(lineTerminator)), 'uint8');
lt = zeros(1, 2, 'uint8');
lt(1:numel(lineTerminator)) = lineTerminator;
fwrite(fid, lt, 'uint8');

fwrite(fid, zeros(1, 18, 'uint8'), 'uint8');
fwrite(fid, tracePointers, 'uint32');
fwrite(fid, fileHeaderPayload, 'uint8');
if fileHeaderPad > 0
    fwrite(fid, zeros(1, fileHeaderPad, 'uint8'), 'uint8');
end

for i = 1:nTraces
    trData = localExtractTraceData(tracesIn(i), i);
    traceHeaderPairs = traceHeaderPairsByTrace{i};
    descriptorPayload = encodeStringSection( ...
        traceHeaderPairs, stringTerminator, lineTerminator, byteOrder);
    [dataPayload, sampleCount] = encodeDataBlock( ...
        trData, traceFormatCode(i), byteOrder);

    expectedDescriptorPayloadBytes = double(traceDescriptorSize(i)) - 32 - double(traceDescriptorPad(i));
    if numel(descriptorPayload) ~= expectedDescriptorPayloadBytes
        error('seg2:write:descriptorSizeMismatch', ...
            'Trace %d descriptor payload size changed between passes.', i);
    end
    if sampleCount ~= traceSampleCount(i)
        error('seg2:write:sampleCountChanged', ...
            'Trace %d sample count changed between passes.', i);
    end
    expectedDataPayloadBytes = double(traceDataSize(i)) - double(traceDataPad(i));
    if numel(dataPayload) ~= expectedDataPayloadBytes
        error('seg2:write:dataSizeMismatch', ...
            'Trace %d data payload size changed between passes.', i);
    end
    fwrite(fid, uint16(hex2dec('4422')), 'uint16');
    fwrite(fid, traceDescriptorSize(i), 'uint16');
    fwrite(fid, traceDataSize(i), 'uint32');
    fwrite(fid, traceSampleCount(i), 'uint32');
    fwrite(fid, traceFormatCode(i), 'uint8');
    fwrite(fid, zeros(1, 19, 'uint8'), 'uint8');
    fwrite(fid, descriptorPayload, 'uint8');
    if traceDescriptorPad(i) > 0
        fwrite(fid, zeros(1, traceDescriptorPad(i), 'uint8'), 'uint8');
    end
    fwrite(fid, dataPayload, 'uint8');
    if traceDataPad(i) > 0
        fwrite(fid, zeros(1, traceDataPad(i), 'uint8'), 'uint8');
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
    error('seg2:write:invalidByteOrder', ...
        'ByteOrder must start with ''little'' or ''big''.');
end
end

function trData = localExtractTraceData(tr, traceIndex)
if isfield(tr, 'data')
    trData = tr.data;
elseif isfield(tr, 'Data')
    trData = tr.Data;
else
    error('seg2:write:missingTraceData', ...
        'Trace %d does not contain a ''data'' field.', traceIndex);
end
validateattributes(trData, {'numeric'}, {'vector'}, mfilename, sprintf('traces(%d).data', traceIndex));
end

function fmtCode = localResolveFormatCode(tr, seg2Struct, defaultFormatCode, traceIndex)
if isfield(tr, 'dataFormatCode')
    fmtCode = uint8(tr.dataFormatCode);
elseif isfield(seg2Struct, 'dataFormatCode')
    fmtCode = uint8(seg2Struct.dataFormatCode);
else
    fmtCode = uint8(defaultFormatCode);
end
if ~ismember(double(fmtCode), [1 2 3 4 5])
    error('seg2:write:invalidFormatCode', ...
        'Trace %d has invalid data format code %d.', traceIndex, fmtCode);
end
end

function traceHeaderPairs = localResolveTraceHeaders(tr, sampleInterval)
if isfield(tr, 'headerPairs')
    traceHeaderPairs = normalizeStringPairs(tr.headerPairs);
elseif isfield(tr, 'headers')
    traceHeaderPairs = normalizeStringPairs(tr.headers);
else
    traceHeaderPairs = struct('Key', {}, 'Value', {});
end

if ~isempty(sampleInterval) && ~localHasKey(traceHeaderPairs, 'SAMPLE_INTERVAL')
    traceHeaderPairs(end + 1) = struct('Key', 'SAMPLE_INTERVAL', 'Value', sampleInterval); %#ok<AGROW>
end
end

function tf = localHasKey(headerPairs, key)
tf = false;
if isempty(headerPairs)
    return;
end
for i = 1:numel(headerPairs)
    if strcmpi(headerPairs(i).Key, key)
        tf = true;
        return;
    end
end
end

function payloadBytes = localExpectedPayloadBytes(sampleCount, formatCode, traceIndex)
count = double(sampleCount);
switch double(formatCode)
    case 1
        payloadBytes = uint32(count * 2);
    case 2
        payloadBytes = uint32(count * 4);
    case 3
        if mod(count, 4) ~= 0
            error('seg2:write:invalidSampleCount20bit', ...
                'Trace %d uses format 3 and requires sample count divisible by 4.', traceIndex);
        end
        payloadBytes = uint32((count / 4) * 10);
    case 4
        payloadBytes = uint32(count * 4);
    case 5
        payloadBytes = uint32(count * 8);
    otherwise
        error('seg2:write:invalidFormatCode', ...
            'Trace %d has unsupported format code %d.', traceIndex, formatCode);
end
end
