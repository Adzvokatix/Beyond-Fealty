with Castle.Tiling_Noise;

package body Castle.Surface_Ice is
   function Frozen (Seed : Castle.Hash.U64; Cover, X, Y : Float) return Boolean is
      Level : constant Float := Gain * Cover;
   begin
      --  No sampling in summer or on a fully frozen lake.
      if Level < Edge / 2.0 then
         return False;
      elsif Level >= Spread + Edge / 2.0 then
         return True;
      end if;
      return Level - Spread * Castle.Tiling_Noise.Sample (Seed, X / Period_M, Y / Period_M) >= Edge / 2.0;
   end Frozen;
end Castle.Surface_Ice;
