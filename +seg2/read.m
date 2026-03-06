function out = read(filename, varargin)
%SEG2.READ Read a SEG-2 seismic file.
%   S = SEG2.READ(FILENAME) reads a SEG-2 file and returns a struct with
%   file-level headers and trace-level data.
%
%   S = SEG2.READ(..., 'ReadData', false) reads headers only.
%   S = SEG2.READ(..., 'TraceIndices', IDX) reads only selected traces.

validateattributes(filename, {'char', 'string'}, {'scalartext'}, mfilename, 'filename', 1);
filename = char(filename);

p = inputParser;
p.FunctionName = 'seg2.read';
addParameter(p, 'ReadData', true, @(x) islogical(x) || isnumeric(x));
addParameter(p, 'TraceIndices', [], @(x) isnumeric(x) || islogical(x));
parse(p, varargin{:});

readData = logical(p.Results.ReadData);
traceIndices = p.Results.TraceIndices;

probeFid = fopen(filename, 'r', 'ieee-le');
if probeFid < 0
    error('seg2:read:openFailed', 'Could not open file: %s', filename);
end
probeCleanup = onCleanup(@() fclose(probeFid)); %#ok<NASGU>

byteOrderMarker = fread(probeFid, 2, '*uint8').';
if numel(byteOrderMarker) ~= 2
    error('seg2:read:shortFile', 'File is too short to be SEG-2: %s', filename);
end

if isequal(byteOrderMarker, uint8([85, 58])) % 0x55 0x3A
    byteOrder = 'little';
elseif isequal(byteOrderMarker, uint8([58, 85])) % 0x3A 0x55
    byteOrder = 'big';
else
    error('seg2:read:invalidMarker', ...
        'Invalid SEG-2 descriptor ID marker in file: %s', filename);
end

clear probeCleanup;

machineFormat = byteOrderMachineFormat(byteOrder);
fid = fopen(filename, 'r', machineFormat);
if fid < 0
    error('seg2:read:openFailed', 'Could not open file with machine format: %s', filename);
end
cleanup = onCleanup(@() fclose(fid)); %#ok<NASGU>

fileDescriptorID = fread(fid, 1, 'uint16=>uint16');
revision = fread(fid, 1, 'uint16=>uint16');
tracePointerSubBlockSize = fread(fid, 1, 'uint16=>uint16');
numTraces = fread(fid, 1, 'uint16=>uint16');

stringTerminatorCount = fread(fid, 1, 'uint8=>uint8');
stringTerminatorBytes = fread(fid, 2, 'uint8=>uint8').';
lineTerminatorCount = fread(fid, 1, 'uint8=>uint8');
lineTerminatorBytes = fread(fid, 2, 'uint8=>uint8').';
fileReservedBytes = fread(fid, 18, 'uint8=>uint8').';

if isempty(fileDescriptorID) || fileDescriptorID ~= hex2dec('3A55')
    error('seg2:read:invalidFileDescriptorID', ...
        'File descriptor block ID is invalid (expected 0x3A55).');
end

if mod(double(tracePointerSubBlockSize), 4) ~= 0
    error('seg2:read:invalidPointerSubblockSize', ...
        'Trace pointer sub-block size must be divisible by 4.');
end

if stringTerminatorCount < 1 || stringTerminatorCount > 2
    error('seg2:read:invalidStringTerminatorCount', ...
        'String terminator count must be 1 or 2.');
end
if lineTerminatorCount < 1 || lineTerminatorCount > 2
    error('seg2:read:invalidLineTerminatorCount', ...
        'Line terminator count must be 1 or 2.');
end

stringTerminator = stringTerminatorBytes(1:double(stringTerminatorCount));
lineTerminator = lineTerminatorBytes(1:double(lineTerminatorCount));

pointerSlots = double(tracePointerSubBlockSize) / 4;
allTracePointers = fread(fid, pointerSlots, 'uint32=>uint32').';
if numel(allTracePointers) < double(numTraces)
    error('seg2:read:missingTracePointers', ...
        'Trace pointer sub-block does not contain %u pointers.', numTraces);
end
tracePointers = allTracePointers(1:double(numTraces));

afterPointerOffset = ftell(fid);
fseek(fid, 0, 'eof');
fileSize = ftell(fid);
fseek(fid, afterPointerOffset, 'bof');

if fileSize < afterPointerOffset
    error('seg2:read:invalidFileSize', ...
        'File is shorter than descriptor/pointer block length.');
end

if numTraces > 0
    tracePointerValues = double(tracePointers);
    if any(tracePointerValues < afterPointerOffset)
        error('seg2:read:invalidTracePointer', ...
            'One or more trace pointers are before the end of the pointer/header section.');
    end
    if any(diff(tracePointerValues) <= 0)
        error('seg2:read:unsortedTracePointers', ...
            'Trace pointers must be strictly increasing.');
    end
    if any(tracePointerValues > (fileSize - 32))
        error('seg2:read:tracePointerOutOfBounds', ...
            'One or more trace pointers are outside valid file bounds.');
    end
    firstTraceOffset = tracePointerValues(1);
else
    firstTraceOffset = fileSize;
end

if firstTraceOffset < afterPointerOffset
    error('seg2:read:invalidFirstTraceOffset', ...
        'First trace offset is before the end of file descriptor headers.');
end
if firstTraceOffset > fileSize
    error('seg2:read:invalidFirstTraceOffset', ...
        'First trace offset exceeds file size.');
end

fileHeaderByteCount = firstTraceOffset - afterPointerOffset;
fileHeaderRawBytes = fread(fid, fileHeaderByteCount, '*uint8').';
[fileHeaderPairs, fileHeaders] = parseStringSection( ...
    fileHeaderRawBytes, stringTerminator, lineTerminator, byteOrder);

if isempty(traceIndices)
    selectedTraceIndices = 1:double(numTraces);
elseif islogical(traceIndices)
    if numel(traceIndices) ~= double(numTraces)
        error('seg2:read:invalidTraceMask', ...
            'Logical TraceIndices must have one element per trace.');
    end
    selectedTraceIndices = find(traceIndices);
else
    selectedTraceIndices = double(traceIndices(:)).';
    if any(mod(selectedTraceIndices, 1) ~= 0) || ...
            any(selectedTraceIndices < 1) || ...
            any(selectedTraceIndices > double(numTraces))
        error('seg2:read:invalidTraceIndices', ...
            'TraceIndices must be integers between 1 and %u.', numTraces);
    end
end

traceTemplate = struct( ...
    'index', [], ...
    'descriptorOffset', uint32(0), ...
    'descriptorBlockSize', uint16(0), ...
    'dataOffset', uint32(0), ...
    'dataBlockSize', uint32(0), ...
    'sampleCount', uint32(0), ...
    'dataFormatCode', uint8(0), ...
    'reservedBytes', uint8([]), ...
    'headerPairs', struct('Key', {}, 'Value', {}), ...
    'headers', struct(), ...
    'data', []);

traces = repmat(traceTemplate, 1, numel(selectedTraceIndices));

for k = 1:numel(selectedTraceIndices)
    traceIndex = selectedTraceIndices(k);
    descriptorOffset = double(tracePointers(traceIndex));
    if descriptorOffset < afterPointerOffset || descriptorOffset > (fileSize - 32)
        error('seg2:read:traceOffsetOutOfBounds', ...
            'Trace %u descriptor offset is outside valid file bounds.', traceIndex);
    end
    fseek(fid, descriptorOffset, 'bof');

    traceDescriptorID = fread(fid, 1, 'uint16=>uint16');
    descriptorBlockSize = fread(fid, 1, 'uint16=>uint16');
    dataBlockSize = fread(fid, 1, 'uint32=>uint32');
    sampleCount = fread(fid, 1, 'uint32=>uint32');
    dataFormatCode = fread(fid, 1, 'uint8=>uint8');
    traceReserved = fread(fid, 19, 'uint8=>uint8').';

    if isempty(traceDescriptorID) || traceDescriptorID ~= hex2dec('4422')
        error('seg2:read:invalidTraceDescriptorID', ...
            'Trace %u does not start with descriptor ID 0x4422.', traceIndex);
    end
    if descriptorBlockSize < 32
        error('seg2:read:invalidDescriptorBlockSize', ...
            'Trace %u descriptor block size is smaller than 32 bytes.', traceIndex);
    end
    descriptorEndOffset = descriptorOffset + double(descriptorBlockSize);
    dataEndOffset = descriptorEndOffset + double(dataBlockSize);
    if descriptorEndOffset > fileSize || dataEndOffset > fileSize
        error('seg2:read:blockOutOfBounds', ...
            'Trace %u descriptor/data block extends beyond file size.', traceIndex);
    end

    descriptorHeaderBytes = double(descriptorBlockSize) - 32;
    traceHeaderRawBytes = fread(fid, descriptorHeaderBytes, '*uint8').';
    [traceHeaderPairs, traceHeaders] = parseStringSection( ...
        traceHeaderRawBytes, stringTerminator, lineTerminator, byteOrder);

    dataOffset = uint32(ftell(fid));
    if readData
        traceDataRawBytes = fread(fid, double(dataBlockSize), '*uint8').';
        traceData = decodeDataBlock( ...
            traceDataRawBytes, sampleCount, dataFormatCode, byteOrder);
    else
        fseek(fid, double(dataBlockSize), 'cof');
        traceData = [];
    end

    traces(k) = struct( ...
        'index', traceIndex, ...
        'descriptorOffset', uint32(descriptorOffset), ...
        'descriptorBlockSize', descriptorBlockSize, ...
        'dataOffset', dataOffset, ...
        'dataBlockSize', dataBlockSize, ...
        'sampleCount', sampleCount, ...
        'dataFormatCode', dataFormatCode, ...
        'reservedBytes', traceReserved, ...
        'headerPairs', traceHeaderPairs, ...
        'headers', traceHeaders, ...
        'data', traceData);
end

out = struct( ...
    'fileName', filename, ...
    'byteOrder', byteOrder, ...
    'revision', revision, ...
    'fileDescriptorID', fileDescriptorID, ...
    'tracePointerSubBlockSize', tracePointerSubBlockSize, ...
    'numTraces', numTraces, ...
    'stringTerminator', stringTerminator, ...
    'lineTerminator', lineTerminator, ...
    'fileReservedBytes', fileReservedBytes, ...
    'fileSizeBytes', uint64(fileSize), ...
    'tracePointers', tracePointers, ...
    'fileHeaderPairs', fileHeaderPairs, ...
    'fileHeaders', fileHeaders, ...
    'traces', traces);
end
