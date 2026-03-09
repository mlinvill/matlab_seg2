% SEG-2 malformed-file fixture tests.
% Run from project root:
%   addpath(genpath(pwd));
%   tests/seg2_negative_fixture_test

rootDir = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(rootDir));

rng(13);

tests = { ...
    @testShortFile, ...
    @testInvalidMarker, ...
    @testInvalidStringTerminatorCount, ...
    @testUnsortedTracePointers, ...
    @testTracePointerOutOfBounds, ...
    @testInvalidTraceDescriptorID, ...
    @testBlockOutOfBounds};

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
    error('seg2:tests:failed', ...
        'seg2_negative_fixture_test encountered %d failing test(s).', nFail);
end

fprintf('SEG-2 malformed-file fixture tests passed.\n');

function testShortFile()
f = localTempSeg2File('short_file');
c = onCleanup(@() localDeleteIfExists(f)); %#ok<NASGU>
fid = fopen(f, 'w', 'ieee-le');
assert(fid >= 0, 'Failed to create short-file fixture.');
fwrite(fid, uint8([1]), 'uint8');
fclose(fid);
localAssertThrows(@() seg2.read(f), 'seg2:read:shortFile');
end

function testInvalidMarker()
[base, cBase] = localCreateValidBaseFile(); %#ok<ASGLU>
f = localTempSeg2File('invalid_marker');
c = onCleanup(@() localDeleteIfExists(f)); %#ok<NASGU>
copyfile(base, f);

fid = fopen(f, 'r+', 'ieee-le');
assert(fid >= 0, 'Failed to open invalid-marker fixture for write.');
fseek(fid, 0, 'bof');
fwrite(fid, uint8([1 2]), 'uint8');
fclose(fid);

localAssertThrows(@() seg2.read(f), 'seg2:read:invalidMarker');
end

function testInvalidStringTerminatorCount()
[base, cBase] = localCreateValidBaseFile(); %#ok<ASGLU>
f = localTempSeg2File('invalid_str_term_count');
c = onCleanup(@() localDeleteIfExists(f)); %#ok<NASGU>
copyfile(base, f);

fid = fopen(f, 'r+', 'ieee-le');
assert(fid >= 0, 'Failed to open invalid terminator fixture for write.');
fseek(fid, 8, 'bof'); % stringTerminatorCount offset in file descriptor block
fwrite(fid, uint8(3), 'uint8');
fclose(fid);

localAssertThrows(@() seg2.read(f), 'seg2:read:invalidStringTerminatorCount');
end

function testUnsortedTracePointers()
[base, cBase] = localCreateValidBaseFile(); %#ok<ASGLU>
f = localTempSeg2File('unsorted_ptrs');
c = onCleanup(@() localDeleteIfExists(f)); %#ok<NASGU>
copyfile(base, f);

fid = fopen(f, 'r+', 'ieee-le');
assert(fid >= 0, 'Failed to open unsorted-pointer fixture for write.');
fseek(fid, 32, 'bof'); % pointer table starts at byte 32
p1 = fread(fid, 1, 'uint32=>uint32');
fseek(fid, 36, 'bof');
fwrite(fid, p1, 'uint32');
fclose(fid);

localAssertThrows(@() seg2.read(f), 'seg2:read:unsortedTracePointers');
end

function testTracePointerOutOfBounds()
[base, cBase] = localCreateValidBaseFile(); %#ok<ASGLU>
f = localTempSeg2File('ptr_oob');
c = onCleanup(@() localDeleteIfExists(f)); %#ok<NASGU>
copyfile(base, f);

d = dir(f);
fid = fopen(f, 'r+', 'ieee-le');
assert(fid >= 0, 'Failed to open pointer-oob fixture for write.');
fseek(fid, 32, 'bof');
fwrite(fid, uint32(double(d.bytes) + 500), 'uint32');
fwrite(fid, uint32(double(d.bytes) + 700), 'uint32');
fclose(fid);

localAssertThrows(@() seg2.read(f), 'seg2:read:tracePointerOutOfBounds');
end

function testInvalidTraceDescriptorID()
[base, cBase] = localCreateValidBaseFile(); %#ok<ASGLU>
f = localTempSeg2File('bad_trace_id');
c = onCleanup(@() localDeleteIfExists(f)); %#ok<NASGU>
copyfile(base, f);

fid = fopen(f, 'r+', 'ieee-le');
assert(fid >= 0, 'Failed to open invalid-trace-id fixture for write.');
fseek(fid, 32, 'bof');
p1 = fread(fid, 1, 'uint32=>uint32');
fseek(fid, double(p1), 'bof');
fwrite(fid, uint16(hex2dec('1234')), 'uint16');
fclose(fid);

localAssertThrows(@() seg2.read(f), 'seg2:read:invalidTraceDescriptorID');
end

function testBlockOutOfBounds()
[base, cBase] = localCreateValidBaseFile(); %#ok<ASGLU>
f = localTempSeg2File('block_oob');
c = onCleanup(@() localDeleteIfExists(f)); %#ok<NASGU>
copyfile(base, f);

fid = fopen(f, 'r+', 'ieee-le');
assert(fid >= 0, 'Failed to open block-oob fixture for write.');
fseek(fid, 32, 'bof');
p1 = fread(fid, 1, 'uint32=>uint32');
fseek(fid, double(p1) + 4, 'bof'); % trace dataBlockSize offset
fwrite(fid, uint32(2^31), 'uint32');
fclose(fid);

localAssertThrows(@() seg2.read(f), 'seg2:read:blockOutOfBounds');
end

function [f, cleanupObj] = localCreateValidBaseFile()
f = localTempSeg2File('valid_base');
cleanupObj = onCleanup(@() localDeleteIfExists(f)); %#ok<NASGU>
data = reshape(1:200, 100, 2);
seg2.write(f, data, ...
    'DataFormatCode', 5, ...
    'ByteOrder', 'little', ...
    'SampleInterval', 0.001);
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
