function values = bytesToUint16(twoByteMatrix, byteOrder)
%SEG2.PRIVATE.BYTESTOUINT16 Convert 2xN bytes into uint16 words.

bytes = uint8(twoByteMatrix);
if size(bytes, 1) ~= 2
    error('seg2:private:bytesToUint16:invalidShape', ...
        'Input must be a 2xN byte matrix.');
end

if isstring(byteOrder)
    byteOrder = char(byteOrder);
end
byteOrder = lower(strtrim(byteOrder));

if startsWith(byteOrder, 'l')
    values = uint16(bytes(1, :)) + bitshift(uint16(bytes(2, :)), 8);
elseif startsWith(byteOrder, 'b')
    values = bitshift(uint16(bytes(1, :)), 8) + uint16(bytes(2, :));
else
    error('seg2:private:bytesToUint16:invalidByteOrder', ...
        'Byte order must begin with ''little'' or ''big''.');
end
end
