function [payload, sampleCount] = encodeDataBlock(data, dataFormatCode, byteOrder)
%SEG2.PRIVATE.ENCODEDATABLOCK Encode numeric data into SEG-2 trace bytes.

validateattributes(data, {'numeric'}, {'vector'}, mfilename, 'data', 1);
data = double(data(:));
sampleCount = uint32(numel(data));

switch double(dataFormatCode)
    case 1 % 16-bit signed integer
        values = round(data);
        values = min(max(values, double(intmin('int16'))), double(intmax('int16')));
        values = int16(values);
        values = localSwapFromHost(values, byteOrder);
        payload = typecast(values, 'uint8').';

    case 2 % 32-bit signed integer
        values = round(data);
        values = min(max(values, double(intmin('int32'))), double(intmax('int32')));
        values = int32(values);
        values = localSwapFromHost(values, byteOrder);
        payload = typecast(values, 'uint8').';

    case 3 % 20-bit floating point (SEG-2 Appendix B)
        if mod(numel(data), 4) ~= 0
            error('seg2:private:encodeDataBlock:invalidSampleCount20bit', ...
                '20-bit SEG-2 format requires sample count divisible by 4.');
        end
        payload = localEncode20Bit(data, byteOrder);

    case 4 % 32-bit IEEE float
        values = single(data);
        values = localSwapFromHost(values, byteOrder);
        payload = typecast(values, 'uint8').';

    case 5 % 64-bit IEEE float
        values = double(data);
        values = localSwapFromHost(values, byteOrder);
        payload = typecast(values, 'uint8').';

    otherwise
        error('seg2:private:encodeDataBlock:unknownFormatCode', ...
            'Unsupported SEG-2 data format code: %d', dataFormatCode);
end

payload = uint8(payload(:)).';
end

function payload = localEncode20Bit(data, byteOrder)
samples = round(double(data(:)));
nSamples = numel(samples);
nGroups = nSamples / 4;

mantissaWords = zeros(4, nGroups, 'uint16');
expNibbles = zeros(4, nGroups, 'uint16');

for i = 1:nSamples
    [expNibble, mantWord] = localEncode20BitSample(samples(i));
    row = mod(i - 1, 4) + 1;
    col = floor((i - 1) / 4) + 1;
    expNibbles(row, col) = expNibble;
    mantissaWords(row, col) = mantWord;
end

expWords = expNibbles(1, :) ...
    + bitshift(expNibbles(2, :), 4) ...
    + bitshift(expNibbles(3, :), 8) ...
    + bitshift(expNibbles(4, :), 12);

payload = zeros(1, nGroups * 10, 'uint8');
for g = 1:nGroups
    base = (g - 1) * 10;
    payload(base + 1:base + 2) = uint16ToBytes(expWords(g), byteOrder);
    payload(base + 3:base + 4) = uint16ToBytes(mantissaWords(1, g), byteOrder);
    payload(base + 5:base + 6) = uint16ToBytes(mantissaWords(2, g), byteOrder);
    payload(base + 7:base + 8) = uint16ToBytes(mantissaWords(3, g), byteOrder);
    payload(base + 9:base + 10) = uint16ToBytes(mantissaWords(4, g), byteOrder);
end
end

function [expNibble, mantWord] = localEncode20BitSample(sample)
if sample == 0
    expNibble = uint16(0);
    mantWord = uint16(0);
    return;
end

isNegative = sample < 0;
magnitude = abs(double(sample));
expVal = 0;
mantissa = magnitude;

while mantissa > 32767 && expVal < 15
    expVal = expVal + 1;
    mantissa = magnitude / (2 ^ expVal);
end
mantissa = round(mantissa);

if mantissa > 32767
    mantissa = 32767;
end
if mantissa < 0
    mantissa = 0;
end

mantissa = uint16(mantissa);
if isNegative && mantissa ~= 0
    mantWord = bitcmp(mantissa, 16);
else
    mantWord = mantissa;
end

expNibble = uint16(expVal);
end

function out = localSwapFromHost(in, byteOrder)
[~, ~, hostEndian] = computer;
hostIsLittle = hostEndian == 'L';
fileIsLittle = startsWith(lower(char(string(byteOrder))), 'l');

out = in;
if xor(hostIsLittle, fileIsLittle)
    out = swapbytes(out);
end
end
