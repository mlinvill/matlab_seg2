function data = decodeDataBlock(rawBytes, sampleCount, dataFormatCode, byteOrder)
%SEG2.PRIVATE.DECODEDATABLOCK Decode SEG-2 trace samples from raw bytes.

sampleCount = double(sampleCount);
rawBytes = uint8(rawBytes(:)).';

if sampleCount == 0
    data = zeros(0, 1);
    return;
end

switch double(dataFormatCode)
    case 1 % 16-bit signed integer
        bytesNeeded = sampleCount * 2;
        payload = localRequireBytes(rawBytes, bytesNeeded, dataFormatCode);
        values = typecast(payload, 'int16');
        values = localSwapToHost(values, byteOrder);
        data = double(values(:));

    case 2 % 32-bit signed integer
        bytesNeeded = sampleCount * 4;
        payload = localRequireBytes(rawBytes, bytesNeeded, dataFormatCode);
        values = typecast(payload, 'int32');
        values = localSwapToHost(values, byteOrder);
        data = double(values(:));

    case 3 % 20-bit floating point (SEG-2 Appendix B)
        if mod(sampleCount, 4) ~= 0
            error('seg2:private:decodeDataBlock:invalidSampleCount20bit', ...
                '20-bit SEG-2 format requires sample count divisible by 4.');
        end
        groups = sampleCount / 4;
        bytesNeeded = groups * 10;
        payload = localRequireBytes(rawBytes, bytesNeeded, dataFormatCode);
        payload = reshape(payload, 10, groups);

        exponentWords = bytesToUint16(payload(1:2, :), byteOrder);
        mant1 = localBytesToInt16(payload(3:4, :), byteOrder);
        mant2 = localBytesToInt16(payload(5:6, :), byteOrder);
        mant3 = localBytesToInt16(payload(7:8, :), byteOrder);
        mant4 = localBytesToInt16(payload(9:10, :), byteOrder);

        mantissas = int32([mant1; mant2; mant3; mant4]);
        negativeMask = mantissas < 0;
        mantissas(negativeMask) = mantissas(negativeMask) + 1;

        exponents = zeros(4, groups, 'double');
        exponents(1, :) = double(bitand(exponentWords, uint16(15)));
        exponents(2, :) = double(bitand(bitshift(exponentWords, -4), uint16(15)));
        exponents(3, :) = double(bitand(bitshift(exponentWords, -8), uint16(15)));
        exponents(4, :) = double(bitand(bitshift(exponentWords, -12), uint16(15)));

        values = double(mantissas) .* (2 .^ exponents);
        data = reshape(values, [], 1);

    case 4 % 32-bit IEEE float
        bytesNeeded = sampleCount * 4;
        payload = localRequireBytes(rawBytes, bytesNeeded, dataFormatCode);
        values = typecast(payload, 'single');
        values = localSwapToHost(values, byteOrder);
        data = double(values(:));

    case 5 % 64-bit IEEE float
        bytesNeeded = sampleCount * 8;
        payload = localRequireBytes(rawBytes, bytesNeeded, dataFormatCode);
        values = typecast(payload, 'double');
        values = localSwapToHost(values, byteOrder);
        data = values(:);

    otherwise
        error('seg2:private:decodeDataBlock:unknownFormatCode', ...
            'Unsupported SEG-2 data format code: %d', dataFormatCode);
end
end

function payload = localRequireBytes(rawBytes, bytesNeeded, formatCode)
if numel(rawBytes) < bytesNeeded
    error('seg2:private:decodeDataBlock:insufficientBytes', ...
        ['Data block has %d bytes, but format %d and sample count ', ...
         'require at least %d bytes.'], numel(rawBytes), formatCode, bytesNeeded);
end
payload = rawBytes(1:bytesNeeded);
end

function out = localSwapToHost(in, byteOrder)
[~, ~, hostEndian] = computer;
hostIsLittle = hostEndian == 'L';
fileIsLittle = startsWith(lower(char(string(byteOrder))), 'l');

out = in;
if xor(hostIsLittle, fileIsLittle)
    out = swapbytes(out);
end
end

function values = localBytesToInt16(twoByteMatrix, byteOrder)
words = bytesToUint16(twoByteMatrix, byteOrder);
values = reshape(typecast(words(:), 'int16'), size(words));
end
