with Castle.Hash;
with Interfaces;

--  The repeating 8-bit field used for clouds, ripples and surface ice.
--  Independent of the renderer, so a float and the water beneath it
--  agree without needing a graphics context.
package Castle.Tiling_Noise with Pure is
   Size : constant := 256;
   subtype Index is Integer range 0 .. Size - 1;
   function Texel (Seed : Castle.Hash.U64; X, Y : Index) return Interfaces.Unsigned_8;
   function Sample (Seed : Castle.Hash.U64; U, V : Float) return Float;
   --  Bilinear, repeating, level zero. U and V are measured in tiles.
end Castle.Tiling_Noise;
