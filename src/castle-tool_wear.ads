with Castle.Equipment; use Castle.Equipment;

--  How much each spare tool has been used since its last service. The
--  colony counts the spares and passes in the number now hanging as Hung.
--  They fill the first hooks for their kind, and a save lists them in
--  that order.
--
--  A hook past the last, or more use than a service interval, raises
--  Constraint_Error here. A release build leaves out the compiler's own
--  checks and must still refuse a damaged save.
package Castle.Tool_Wear is
   type Spares (Hooks : Positive) is private;  --  this many for each kind of tool

   function Uses (S : Spares; T : Tool; Hook : Positive) return Natural;
   function Any_Worn (S : Spares) return Boolean;
   --  The first Packed entries are still on the road. Taking a loan only
   --  touches the suffix already set out. New returns join that suffix.
   --  Every accessible spare needs a service first. False when none are hanging.
   function All_Due (S : Spares; T : Tool; Hung : Natural; Packed : Natural := 0) return Boolean;

   --  A returned or newly made tool goes on the next free hook.
   procedure Hang (S : in out Spares; T : Tool; Hung, Uses : Natural);
   --  The least used goes out, or the first of those that tie. The last
   --  spare moves to its hook.
   procedure Take (S : in out Spares; T : Tool; Hung : Natural; Uses : out Natural;
                   Packed : Natural := 0);
   --  Service the first spare that is due. False if none is.
   function Service (S : in out Spares; T : Tool; Hung : Natural; Packed : Natural := 0) return Boolean;

   procedure Restore (S : in out Spares; T : Tool; Hook : Positive; Uses : Natural);
   procedure Clear (S : in out Spares);
private
   type Wear_Table is array (Tool range <>, Positive range <>) of Natural;
   type Spares (Hooks : Positive) is record
      Wear : Wear_Table (Tool, 1 .. Hooks) := [others => [others => 0]];
   end record;
end Castle.Tool_Wear;
