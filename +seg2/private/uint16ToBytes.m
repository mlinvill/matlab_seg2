function bytes = uint16ToBytes(values, byteOrder)
%SEG2.PRIVATE.UINT16TOBYTES Convert uint16 words to a row byte vector.

values = uint16(values(:)).';
lo = uint8(bitand(values, uint16(255)));
hi = uint8(bitshift(values, -8));

if isstring(byteOrder)
    byteOrder = char(byteOrder);
end
byteOrder = lower(strtrim(byteOrder));

if startsWith(byteOrder, 'l')
    bytes = reshape([lo; hi], 1, []);
elseif startsWith(byteOrder, 'b')
    bytes = reshape([hi; lo], 1, []);
else
    error('seg2:private:uint16ToBytes:invalidByteOrder', ...
        'Byte order must begin with ''little'' or ''big''.');
end
end
