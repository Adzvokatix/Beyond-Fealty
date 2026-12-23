with Castle.Hash;

--  The 15-minute climate step supplies the cover. Sample the same
--  patch of water at the float in any view and in headless runs.
package Castle.Surface_Ice with Pure is
   Period_M : constant := 23.0;
   Gain     : constant := 1.6;
   Spread   : constant := 0.6;
   Edge     : constant := 0.15;

   function Frozen (Seed : Castle.Hash.U64; Cover, X, Y : Float) return Boolean;
   --  The midpoint of the soft edge marks the limit of open water.
   --  This says nothing about whether the ice can carry weight.
end Castle.Surface_Ice;
