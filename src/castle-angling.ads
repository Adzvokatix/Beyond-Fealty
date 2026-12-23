with Castle.Fishing_Grounds;
with Castle.Math;

--  Each rod has exactly one home or one borrower. The rod slot and the
--  place to stand at a bank are independent. A staff member carries the
--  resulting goods under the same rules as any other load.
package Castle.Angling is
   package FG renames Castle.Fishing_Grounds;
   subtype Slot is FG.Rod_Id;
   type Step is (On_Rack, To_Rack, Taking, To_Bank, Casting, Watching,
                 Reeling_In, Landing, Delivering, Returning, Putting_Back,
                 Dropped, To_Dropped, Picking_Up,
                 To_Lake, To_Door, To_Hooks, Hanging);
   subtype Outing is Step range To_Rack .. Watching;
   subtype On_Bank is Step range Casting .. Landing;
   type Loan is record
      Doing : Step := On_Rack;
      Hand  : Natural := 0;
      Bank  : Natural range 0 .. FG.Max_Grounds := 0;
      Place : Natural range 0 .. Slot'Last := 0;
      Lake  : Natural := 0;  --  one surveyed zone, independent of house renumbering
      Loose : Castle.Math.Vec3 := (0.0, 0.0, 0.0);
   end record;
   type Rods is array (Slot) of Loan;
   function Seeking (Doing : Step) return Boolean is (Doing in Outing | To_Lake);
   function On_Line (Rod : Loan) return Boolean is
     (Rod.Lake > 0 and then Rod.Doing in Landing | To_Door .. Hanging | Dropped .. Picking_Up);

   function All_In (Kit : Rods) return Boolean;
   function Held_By (Kit : Rods; Worker : Positive) return Natural;
   function Free (Kit : Rods; Bank : FG.Ground_Id; Place : Slot) return Boolean;
   function Valid (Kit : Rods; List : FG.Grounds; Members : Natural) return Boolean;
   --  The caller checks individual tasks, terrain and storage.
   procedure Withdraw (Kit : in out Rods; Bank : FG.Ground_Id);
   --  Forget a permission immediately, even if its ID is used again
   --  before the worker's next step. A hooked catch is already earned.
   procedure Let_Go (Rod : in out Loan; At_Feet : Castle.Math.Vec3; Progress : Float);
   --  Interrupted while reaching for the pole or while carrying it.
   --  A loose rod remains where it was left, including on a failed rescue.

   Catch_Size : constant := 2;
   Grip_At    : constant := 0.30;
   Release_At : constant := 0.70;
   function In_Hand (Doing : Step; Progress : Float) return Boolean;
end Castle.Angling;
