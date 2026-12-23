--  Only the fresh pounds need dates. The rest of a load is salted.
--  Keeping these with the physical load lets a tray, cart or barrel
--  take part of a batch without restarting its age.
package Castle.Meat_Ages is
   pragma Pure;
   type Stock (Capacity : Positive) is private;
   function Pounds (S : Stock) return Natural;
   No_Date : constant := Natural'Last;
   function Oldest (S : Stock; Skip : Natural := 0) return Natural;
   function Same_Age (S : Stock; Skip : Natural := 0) return Natural;
   procedure Add (S : in out Stock; Amount : Natural; Cut : Positive);
   --  Other workers leave the oldest Reserved pounds for a pending pickup.
   procedure Move (From, To : in out Stock; Amount : Natural; Reserved : Natural := 0);
   procedure Clear (S : in out Stock);
private
   type Dates is array (Positive range <>) of Natural;
   type Stock (Capacity : Positive) is record
      N : Natural := 0;
      Cut : Dates (1 .. Capacity) := [others => 0];
   end record;
end Castle.Meat_Ages;
