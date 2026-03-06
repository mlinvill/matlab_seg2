function n = align4(value)
%SEG2.PRIVATE.ALIGN4 Round up integer value to the next multiple of 4.
n = 4 * ceil(double(value) / 4);
end
