function machineFormat = byteOrderMachineFormat(byteOrder)
%SEG2.PRIVATE.BYTEORDERMACHINEFORMAT Convert byte-order label to fopen format.

if isstring(byteOrder)
    byteOrder = char(byteOrder);
end
byteOrder = lower(strtrim(byteOrder));

if startsWith(byteOrder, 'l')
    machineFormat = 'ieee-le';
elseif startsWith(byteOrder, 'b')
    machineFormat = 'ieee-be';
else
    error('seg2:private:byteOrderMachineFormat:invalidOrder', ...
        'Byte order must begin with ''little'' or ''big''.');
end
end
