with Ada.Numerics.Elementary_Functions;
with Castle.Blocks;
with Castle.Dims; use Castle.Dims;
with Castle.Domestic;
with Castle.Maps;
with Castle.Pallets;

package body Castle.Fisher_Huts is
   package B renames Castle.Buildings;
   package Shores renames Castle.Fishing_Banks.Lake_Shores;
   use type B.Stage, Shores.Verdict;

   Side_B : constant := Integer (Shores.Hut_M * Blocks_Per_Meter);
   Mid : constant := Float (Side_B - 1) * 0.5;  --  from centre of first post, blocks
   Block_M : constant := 1.0 / Float (Blocks_Per_Meter);
   Half : constant := Shores.Hut_M * 0.5;
   Door_Half : constant := Float (B.Door_W_B) * Block_M * 0.5;
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   package Rods renames Castle.Angling_Geometry;

   function Bed_Frame (P : Plan) return Castle.Poses.Frame is
     (Pallets.Rest (P.Bed_Stand, P.Bed_Stand - P.V, Pallet_Tuck_M));

   function On_Hook (P : Plan; I : Hook_Id) return Castle.Poses.Frame is
      use Ada.Numerics.Elementary_Functions;
      --  Small twists on the iron. Keep each lip on its point.
      Yaw : constant array (Hook_Id) of Float := [0.12, 2.91, -0.04, -2.99, -0.15];
      Size : constant array (Hook_Id) of Float := [0.95, 1.03, 0.88, 0.98, 0.92];
      X : constant Vec3 := P.U * Cos (Yaw (I)) + P.V * Sin (Yaw (I));
   begin
      return (X * Size (I), Cross (Up, X) * Size (I), Up * Size (I), Hook (P, I));
   end On_Hook;

   function Rod_Frame (P : Plan; Which : Rods.Slot) return Castle.Poses.Frame is
      Base : Poses.Frame := (P.V * (-1.0), P.U, Up, P.Centre);
   begin
      --  Use the familiar binding and hand motion without installing
      --  a whole tool rack. Either numbered rod rests in this one slot.
      Base.O := Base.O + (P.Rod + Up * Rods.Balance_M - Rods.Rack_Grip (Base, Which));
      Base.O.Z := P.Centre.Z;
      return Base;
   end Rod_Frame;

   function Rod_Feet (P : Plan; Right_Handed : Boolean) return Vec3 is
     (Rods.Rack_Feet (Rod_Frame (P, 1), 1, Right_Handed));

   procedure Place_Rest (P : in out Plan) is
      --  Either of two depths at the side wall. On an oblique grid one
      --  worker's cell may clip the foot of the rest, so also try a
      --  handspan to either side. Choose once, even in an empty room.
      type Offset is record U, V : Float; end record;
      Positions : constant array (1 .. 4) of Offset :=
        [(2.36, 0.0), (2.22, 0.0), (2.36, 0.18), (2.36, -0.18)];
      function Open (Feet : Vec3; D : Nav.Drawn_House) return Boolean is
         Step : constant := Nav.Cell_M;
         X : constant Float := Float'Floor (Feet.X / Step) * Step;
         Y : constant Float := Float'Floor (Feet.Y / Step) * Step;
         Cell : constant Nav.Kept_Corners :=
           [(X, Y, 0.0), (X + Step, Y, 0.0), (X + Step, Y + Step, 0.0), (X, Y + Step, 0.0)];
      begin
         return (for all I in 1 .. D.Walls => not Nav.Overlap (Cell, D.Wall (I)));
      end Open;
   begin
      for Q of Positions loop
         P.Rod := P.Centre + P.U * Q.U + P.V * Q.V + Up * 0.10;
         P.Rod_Stand := Rod_Feet (P, True);
         declare
            D : constant Nav.Drawn_House := Walking (P, [others => True]);
         begin
            if Open (P.Rod_Stand, D) and then Open (Rod_Feet (P, False), D) then
               return;
            end if;
         end;
      end loop;
      raise Program_Error with "no clear rod stance on a surveyed grid";
   end Place_Rest;

   function Design (S : Shores.Site) return Plan is
      use Castle.Maps;
      P : Plan;
      F : B.House renames P.Frame;
      Turn : constant Integer := (case S.Way mod 4 is when 1 => 1, when 3 => -1, when others => 0);
      Along : constant Flow_Dir := Flow_Dir ((S.Way - Turn) mod 8);
      function Place (U, V : Float) return Vec3 is (S.Centre + S.U * U + S.V * V);
   begin
      if S.Result /= Shores.Suitable then
         raise Constraint_Error with "a hut requires a surveyed lake lot";
      end if;
      P.Centre := S.Centre;
      P.U := S.U;
      P.V := S.V;
      F.Ux := Dir_DX (Along);
      F.Uy := Dir_DY (Along);
      F.Vx := -F.Uy;
      F.Vy := F.Ux;
      --  The survey snaps the middle to a block corner. Count back to
      --  the centre of the first post in the unturned, integer frame.
      F.Fx := Integer (S.Centre.X / Block_M - 0.5 - Mid * Float (F.Ux + F.Vx));
      F.Fy := Integer (S.Centre.Y / Block_M - 0.5 - Mid * Float (F.Uy + F.Vy));
      F.Pad := Integer (S.Centre.Z / Block_M);
      F.W := Side_B;
      F.D := Side_B;
      F.Turn := Turn;
      if Turn /= 0 then
         F.Fitted := True;
         F.Turn_Ground := True;
         F.Walk := True;
         F.Piv_U := Mid;
         F.Piv_V := Mid;
      end if;
      --  A level apron faces the kept working strip. There is no road
      --  stair here, nor an implied path through the lot.
      F.Front := [others => B.Apron_Front_B];
      F.Door_Row := F.Pad - 1;
      F.Openings (1) := (B.Front, (Side_B - B.Door_W_B) / 2, B.Door_W_B, 0, B.Door_H_B);
      F.Openings (2) := (B.Front, 4, B.Window_B, B.Window_Up_B, B.Window_B);
      F.Openings (3) := (B.Right, 16, B.Window_B, B.Window_Up_B, B.Window_B);
      F.Open_N := 3;
      F.Truss := True;
      F.Gable_Courses := True;
      F.Sill := True;
      F.Jambs := False;
      F.Ridge := True;
      F.Full := True;

      P.Threshold := Place (0.0, -Mid * Block_M);
      P.Landing := S.Landing;
      --  Keep exact contact distances. These points leave a whole
      --  walking cell clear even when a diagonal clips a corner.
      P.Inside := Place (0.0, -1.25);
      P.Bed := Place (-1.70, 1.28);
      P.Bed_Stand := P.Bed - P.V * 1.58;
      P.Smoking_Rack := Place (0.90, 2.04);
      P.Rack_Stand := P.Smoking_Rack - P.V * 0.96;
      declare
         Fire : constant Domestic.Site := Domestic.Layout (F).Hearth;
      begin
         P.Hearth := Place ((Fire.U - Mid) * Block_M, (Fire.V - Mid) * Block_M);
         P.Hearth_Stand := P.Hearth + P.V * 0.80;
      end;
      Place_Rest (P);
      return P;
   end Design;

   function Schedule (P : Plan; Planks_Per_Log, Thatch_Per_Sheaf : Positive) return Bill is
      use Castle.Blocks;
      Amount : Bill;
      procedure Note (Bx, By, Bz : Integer; M : Material; S : B.Stage; State : Natural) is
         pragma Unreferenced (Bx, By, Bz, State);
      begin
         if M = Air then
            return;
         end if;
         Amount.Work (S) := Amount.Work (S) + 1;
         if S /= B.Dress then
            case M is
               when Footpath    => Amount.Earth := Amount.Earth + 1;
               when Log | Plank => Amount.Timber := Amount.Timber + 1;
               when Daub        => Amount.Daub := Amount.Daub + 1;
               when Thatch      => Amount.Thatch := Amount.Thatch + 1;
               when others      => raise Program_Error with "unpriced hut material";
            end case;
         end if;
      end Note;
      procedure Count is new B.Blueprint (Note);
   begin
      Count (P.Frame);
      Amount.Logs := 1 + (Amount.Timber - 1) / Planks_Per_Log;
      Amount.Sheaves := 1 + (Amount.Daub + Amount.Thatch - 1) / Thatch_Per_Sheaf;
      return Amount;
   end Schedule;

   function Box (P : Plan; Centre : Vec3; X, Y : Float) return Nav.Kept_Corners is
      U : constant Vec3 := P.U * X;
      V : constant Vec3 := P.V * Y;
   begin
      return [Centre - U - V, Centre + U - V, Centre + U + V, Centre - U + V];
   end Box;

   function Footprint (P : Plan; Item : Fitting) return Nav.Kept_Corners is
     (case Item is
         when Pallet      => Box (P, P.Bed, 0.40, 0.95),
         when Pole        => Box (P, P.Rod, 0.10, 0.10),
         when Smoke_Frame => Box (P, P.Smoking_Rack, 0.70, 0.35),
         when Fire_Bed    => Box (P, P.Hearth, Domestic.Hearth_X, Domestic.Hearth_Y));

   function Walking (P : Plan; Installed : Fixtures := [others => False]) return Nav.Drawn_House is
      D : Nav.Drawn_House;
      Side : constant Float := Half - Block_M * 0.5;
      Wing : constant Float := (Half - Door_Half) * 0.5;
      procedure Add (Piece : Nav.Kept_Corners) is
      begin
         D.Walls := D.Walls + 1;
         D.Wall (D.Walls) := Piece;
      end Add;
   begin
      D.Ground_Kept := True;
      D.Box := (P.Centre.X, P.Centre.Y, P.Centre.X, P.Centre.Y);
      D.Z := P.Frame.Pad;
      Add (Box (P, P.Threshold - P.U * (Wing + Door_Half), Wing, Block_M * 0.5));
      Add (Box (P, P.Threshold + P.U * (Wing + Door_Half), Wing, Block_M * 0.5));
      Add (Box (P, P.Centre + P.V * Side, Half, Block_M * 0.5));
      Add (Box (P, P.Centre - P.U * Side, Block_M * 0.5, Half - Block_M));
      Add (Box (P, P.Centre + P.U * Side, Block_M * 0.5, Half - Block_M));
      --  Hold the middle of the doorway open on the half-metre walk
      --  grid. Leave half a block at each jamb as on a turned hovel.
      D.Doors := 1;
      D.Door (1) := Box (P, P.Threshold - P.V * (0.75 * Block_M),
                        Door_Half - Block_M * 0.5, 3.25 * Block_M);
      for Item in Fitting loop
         if Installed (Item) then
            Add (Footprint (P, Item));
         end if;
      end loop;
      return D;
   end Walking;
end Castle.Fisher_Huts;
