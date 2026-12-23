separate (Castle.Colony)
package body Granaries is

   --  What one takes of its farmstead: a block of whole places, Across of them along the front and Deep of
   --  them back.  Its walls stand on the inner edges of the outer ones (Castle.Buildings: Crib_W_B, Crib_D_B
   --  are made to it), so that three by two places lie whole inside and the row round them is the ground its
   --  builders work from.  While it is raised the row before those is its yard: its logs and straw lie there.
   Across : constant := 5;
   Deep   : constant := 4;
   Yard   : constant := 1;
   --  The same in its design's blocks, by the middles of places: the first and the last along the front, the
   --  yard's, the first and the last of its own (half a place either way tells one from the next).
   Lo_U : constant := -1.5;
   Hi_U : constant := 14.5;
   Yard_V : constant := -5.5;
   Lo_V : constant := -1.5;
   Hi_V : constant := 10.5;
   Half_Place : constant := 2.0;

   type Refused_For is
     (Nothing_Amiss, Held_Off, Not_A_Farmstead, Not_Whole, Not_Made, Stands_There, No_Spot, Houses_Full);
   Refused : Refused_For := Nothing_Amiss;

   function Refusal return String is
     (case Refused is
         when Nothing_Amiss   => "",
         when Held_Off        => "granaries are held off",
         when Not_A_Farmstead => "it is no farmstead",
         when Not_Whole       => "only a farmstead put down whole has the room for one",
         when Not_Made        => "its ground is still being made level",
         when Stands_There    => "it has its granary",
         when No_Spot         => "no level ground five metres each way on it is clear of trees and rock",
         when Houses_Full     => "the colony has as many buildings as it can keep");

   function Of_Zone (Z : Natural) return Natural is
   begin
      if Z > 0 then
         for H in 1 .. N_Houses loop
            if Houses (H).Zone = Z and then Is_Granary (Houses (H).F) then
               return H;
            end if;
         end loop;
      end if;
      return 0;
   end Of_Zone;

   --  Where a point lies in the design of house H (blocks): back through its turn, if it is drawn turned.
   procedure In_Design (H : Positive; P : Vec3; U, V : out Float) is
      F : CB.House renames Houses (H).F;
   begin
      CB.Back_Turn (F, Frame_U (F, P), Frame_V (F, P), U, V);
   end In_Design;

   --  P lies under its walls as they are drawn, or within Out_B blocks of them.
   function Under_It (H : Positive; P : Vec3; Out_B : Float := 0.0) return Boolean is
      F : CB.House renames Houses (H).F;
      U, V : Float;
   begin
      In_Design (H, P, U, V);
      return U in -0.5 - Out_B .. Float (F.W) - 0.5 + Out_B and then V in -0.5 - Out_B .. Float (F.D) - 0.5 + Out_B;
   end Under_It;

   --  (one of its own six places: its middle is between the walls, as no other's is)
   function Its_Own (H : Positive; C : Positive) return Boolean is
     (Cells (C).Zone = Houses (H).Zone and then not Cells (C).Overflow and then Under_It (H, Cells (C).Centre));

   --  While it stands, the row round its walls; while it is raised or taken down, all of its ground and its yard.
   function Shuts (C : Positive) return Boolean is
      H : constant Natural := (if Cells (C).Overflow then 0 else Of_Zone (Cells (C).Zone));
      U, V : Float;
   begin
      if H = 0 then
         return False;
      end if;
      In_Design (H, Cells (C).Centre, U, V);
      return U > Lo_U - Half_Place and then U < Hi_U + Half_Place and then V < Hi_V + Half_Place
        and then V > (if Houses (H).Built then Lo_V else Yard_V) - Half_Place
        and then not (Houses (H).Built and then Its_Own (H, C));
   end Shuts;

   ------------------------------------------------------------------ what it keeps

   --  The places of the hatch's side, where whoever looks in sees them, and the ones past the middle are grain's;
   --  the seed for the next sowing lies by itself at the left end.
   function Kept_For (C : Positive) return Item_Kind is
      H : constant Natural := Of_Zone (Cells (C).Zone);
      U, V : Float;
   begin
      if H = 0 then
         return Nothing;
      end if;
      In_Design (H, Cells (C).Centre, U, V);
      return (if U > Lo_U + 6.0 then Grain elsif V < Lo_V + 6.0 then Seed_Grain else Vegetable_Seed);
   end Kept_For;

   --  Nobody goes in.  Whoever is to reach a point within one from when its ground is marked out stands on the
   --  ground before its hatch: at the left of it, its middle or its right, as the point lies.  (The two kinds
   --  of seed lie one behind the other at the left end and come together: who has the vegetables' stands at
   --  the middle.)  Aside: how far to either side of the middle; V: how far back from its front wall, in its
   --  design; Up: over its ground, in blocks.
   function By_Hatch (P : Vec3; Aside, Square_V, Turned_V, Up : Float) return Vec3 is
   begin
      for H in 1 .. N_Houses loop
         if Is_Granary (Houses (H).F) and then Houses (H).Pad_Done and then Under_It (H, P) then
            declare
               F    : CB.House renames Houses (H).F;
               Mid  : constant Float := Float (F.Openings (1).Offset) + 0.5 * Float (F.Openings (1).Width - 1);
               U, V : Float;
               Q    : Vec3;
            begin
               In_Design (H, P, U, V);
               Q := Drawn_Point (F, (if U < Mid - Half_Place then (if V < Lo_V + 6.0 then Mid - Aside else Mid)
                                     elsif U > Mid + Half_Place then Mid + Aside else Mid),
                                 (if F.Turn = 0 then Square_V else Turned_V));
               return (Q.X, Q.Y, Pad_Z (F) + 0.25 * Up);
            end;
         end if;
      end loop;
      return P;
   end By_Hatch;
   --  (drawn turned, half a block further out: a half metre of the walking map that any of its wall is in is no
   --  ground)
   function Before_Hatch (P : Vec3) return Vec3 is
     (By_Hatch (P, Aside => 2.5, Square_V => -3.0, Turned_V => -3.5, Up => 0.0));
   function On_Sill (P : Vec3) return Vec3 is
     (By_Hatch (P, Aside => 1.5, Square_V => 0.0, Turned_V => 0.0, Up => Float (CB.Crib_Up_B) + 0.25));

   --  The lot's places as its granary has them: its own on its raised floor from when it stands until it is gone,
   --  and each of them, and of the ground round it, open if nothing shuts it.
   procedure Set_Places (Z : Positive) is
      H    : constant Natural := Of_Zone (Z);
      Rise : constant Float := 0.25 * Float (CB.Crib_Up_B);
   begin
      for C in 1 .. N_Cells loop
         if Cells (C).Zone = Z and then not Cells (C).Overflow then
            declare
               Cl : Cell renames Cells (C);
            begin
               if Cl.Fit = Ground and then H > 0 and then Houses (H).Built and then Its_Own (H, C) then
                  Cl.Fit := Crib;
                  Cl.Centre.Z := Cl.Centre.Z + Rise;
               elsif Cl.Fit = Crib and then H = 0 then
                  Cl.Fit := Ground;
                  Cl.Centre.Z := Cl.Centre.Z - Rise;
               end if;
               Cl.Closed := Zones (Z).Leaving or else (Box_Fell_On and then Cell_Has_Trunk (C)) or else Cell_In_Rock (C)
                 or else Stores_Moved or else Cell_Spoken_For (C) or else Cell_To_Make (C);
            end;
         end if;
      end loop;
      Zones_Ver := Zones_Ver + 1;
   end Set_Places;

   --  A porter's: what lies out on the lot of what its granary has room for, to be carried in.  Whoever has a
   --  load of it there takes it to the granary (Go_Store).
   function Send (I : Positive) return Boolean is
      M : Member renames Band (I);
   begin
      for D in 1 .. N_Cells loop
         if Cells (D).Fit = Crib and then not Cells (D).Closed and then not Failed (M, Cell_Base + D) then
            declare
               K      : constant Item_Kind := Kept_For (D);
               Best   : Natural := 0;
               Best_D : Float := Float'Last;
            begin
               for S in 1 .. N_Cells loop
                  if Cells (S).Zone = Cells (D).Zone and then Cells (S).Fit /= Crib and then Cells (S).Kind = K
                    and then Cells (S).Count > Cells (S).Outgoing and then not Failed (M, Cell_Base + S)
                    and then Takes (D, K, Natural'Min (Carry_Limit (K), Cells (S).Count - Cells (S).Outgoing))
                    and then Flat_Dist (M.Pos, Cells (S).Centre) < Best_D
                  then
                     Best := S;
                     Best_D := Flat_Dist (M.Pos, Cells (S).Centre);
                  end if;
               end loop;
               if Best > 0 then
                  --  (a way to its hatch first: a load lifted and laid down again gets nobody anywhere)
                  if not Route_To (M, Cells (D).Centre, 0.6) then
                     Remember_Failure (M, Cell_Base + D);
                  elsif Go_Take (I, K, Carry_Limit (K), For_Store, Source => Best) then
                     return True;
                  end if;
               end if;
            end;
         end if;
      end loop;
      return False;
   end Send;

   ------------------------------------------------------------------ where it goes

   Most : constant := 16;               --  a side of the table a lot's places are read into
   type Place_Table is array (0 .. Most - 1, 0 .. Most - 1) of Natural;

   --  The places of zone Z by their column along its front and their row back from it (0: none there).
   procedure Read_Lot (Z : Positive; T : out Place_Table; Cols, Rows : out Natural) is
      Fr : constant Box_Frame := Zone_Frame (Z);
   begin
      T := [others => [others => 0]];
      Cols := 0;
      Rows := 0;
      for C in 1 .. N_Cells loop
         if Cells (C).Zone = Z and then not Cells (C).Overflow then
            declare
               P : Vec3 renames Cells (C).Centre;
               U : constant Integer := Integer (Float'Floor (Box_U (Fr, P.X, P.Y)));
               V : constant Integer := Integer (Float'Floor (Box_V (Fr, P.X, P.Y) - Path_Width_M / 2.0));
            begin
               if U in T'Range (1) and then V in T'Range (2) then
                  T (U, V) := C;
                  Cols := Natural'Max (Cols, U + 1);
                  Rows := Natural'Max (Rows, V + 1);
               end if;
            end;
         end if;
      end loop;
   end Read_Lot;

   function Logs_Lie (P : Vec3; Within : Float) return Boolean is
     (for some K in 1 .. N_Piles => Piles (K).Count > 0 and then Flat_Dist (Piles (K).Centre, P) < Within);

   --  Of all the blocks of places it could take, the one with the least lying on it: the seed kept for the
   --  next sowing counts for more, nobody can sow while it is carried off.  Of those alike the one at the
   --  back, a place's width left free behind it and beside it, for whoever stores there and whoever builds.
   --  Mid: the middle of the building.  None is taken where the ground is not the lot's level, where a tree
   --  or rock stands in it, or under a cart.
   procedure Choose (Z : Positive; Mid : out Vec3; Found : out Boolean) is
      T : Place_Table;
      Cols, Rows : Natural;
      Best : Natural := Natural'Last;

      procedure Try (C0, R0 : Integer) is
         First : constant Natural := T (C0, R0);
         Cost  : Natural := 0;
         Sum   : Vec3 := (0.0, 0.0, 0.0);
      begin
         for U in C0 .. C0 + Across - 1 loop
            for V in R0 - Yard .. R0 + Deep - 1 loop
               declare
                  C : constant Natural := T (U, V);
               begin
                  if First = 0 or else C = 0 or else Cells (C).Fit /= Ground
                    or else abs (Cells (C).Centre.Z - Cells (First).Centre.Z) > 0.01
                    or else Cell_Has_Trunk (C) or else Cell_In_Rock (C) or else Cell_By_Fire (C)
                    or else Under_Cart (C)
                  then
                     return;
                  end if;
                  Cost := Cost
                    + (if Cells (C).Count = 0 and then Cells (C).Incoming = 0 then 0
                       elsif Seeds.Kept (Cells (C)) then 500 else 100)
                    + (if Logs_Lie (Cells (C).Centre, 0.9) then 100 else 0);
                  if V >= R0 then
                     Sum := Sum + Cells (C).Centre;
                  end if;
               end;
            end loop;
         end loop;
         declare
            Behind : constant Natural := Rows - Deep - R0;
            Beside : constant Natural := Natural'Min (C0, Cols - Across - C0);
         begin
            Cost := Cost + 10 * (if Behind = 0 then 3 else Behind - 1) + 2 * (if Beside = 0 then 3 else Beside - 1)
              + (if C0 < Cols - Across - C0 then 1 else 0);
         end;
         if Cost < Best then
            Best := Cost;
            Mid := Sum * (1.0 / Float (Across * Deep));
         end if;
      end Try;
   begin
      Mid := (0.0, 0.0, 0.0);
      Read_Lot (Z, T, Cols, Rows);
      for R0 in Yard .. Rows - Deep loop
         for C0 in 0 .. Cols - Across loop
            Try (C0, R0);
         end loop;
      end loop;
      Found := Best < Natural'Last;
   end Choose;

   --  Its design set out about Mid with the lot's way in, (Nx, Ny) a unit, going from its front wall to its
   --  back: on the block grid along a path that runs with it; beside one at 45 degrees its blocks stand
   --  square to the grid about the same middle and are drawn turned an eighth, as a storehouse's are
   --  (Store_Turned: the turn is about the point that carries its middle to where it is wanted).
   procedure Set_Out (Mid : Vec3; Nx, Ny : Float; G : out CB.House; Ok : out Boolean) is
      C45    : constant Float := 0.707_106_78;
      Aslant : constant Boolean := abs Nx > 0.01 and then abs Ny > 0.01;
      Vx     : constant Float := (if Aslant then C45 * (Nx + Ny) else Nx);
      Vy     : constant Float := (if Aslant then C45 * (Ny - Nx) else Ny);
   begin
      G := CB.Granary_Design;
      Give_Timbers (G);
      G.Vx := Integer (Float'Rounding (Vx));
      G.Vy := Integer (Float'Rounding (Vy));
      Ok := abs (Vx - Float (G.Vx)) < 0.01 and then abs (Vy - Float (G.Vy)) < 0.01
        and then abs G.Vx + abs G.Vy = 1;
      if not Ok then
         return;                               --  (its path runs neither with the grid nor at 45 degrees to it)
      end if;
      G.Ux := abs G.Vy;
      G.Uy := abs G.Vx;
      G.Pad := B (Mid.Z + 0.01);
      declare
         Mid_U : constant Float := Float (G.W - 1) / 2.0;
         Mid_V : constant Float := Float (G.D - 1) / 2.0;
      begin
         G.Fx := Integer (Float'Rounding (Mid.X * 4.0 - 0.5 - Mid_U * Float (G.Ux) - Mid_V * Float (G.Vx)));
         G.Fy := Integer (Float'Rounding (Mid.Y * 4.0 - 0.5 - Mid_U * Float (G.Uy) - Mid_V * Float (G.Vy)));
         if Aslant then
            G.Turn := 1;
            G.Turn_Ground := True;
            G.Walk := True;
            declare
               At_M : constant Vec3 := H_Point (G, Mid_U, Mid_V);
               Du   : constant Float := ((Mid.X - At_M.X) * Float (G.Ux) + (Mid.Y - At_M.Y) * Float (G.Uy)) * 4.0;
               Dv   : constant Float := ((Mid.X - At_M.X) * Float (G.Vx) + (Mid.Y - At_M.Y) * Float (G.Vy)) * 4.0;
               Sn   : constant Float := Float (G.Turn * (G.Ux * G.Vy - G.Uy * G.Vx)) * C45;
               K    : constant Float := 1.0 / (2.0 * (1.0 - C45));
            begin
               G.Piv_U := Mid_U + K * ((1.0 - C45) * Du - Sn * Dv);
               G.Piv_V := Mid_V + K * (Sn * Du + (1.0 - C45) * Dv);
            end;
         end if;
      end;
   end Set_Out;

   ------------------------------------------------------------------ ordered, and ordered down

   procedure Take_Down (H : Positive; On : Boolean) is
      Hs : House_Rec renames Houses (H);
      Back : Natural;
   begin
      Refused := Nothing_Amiss;
      if Hs.Raze = On then
         return;
      end if;
      Set_Raze_Order (H, On);
      if not On and then Hs.Placed = Hs.Total and then Hs.Total > 0 then
         Finish_House (H);                     --  (not a block of it is off yet: it stands as it did)
      elsif On and then Hs.Built then          --  (as it was put up, the other way: at its last block)
         Hs.Built := False;
         Hs.Placed := Hs.Total;
      elsif On and then Hs.Placed = 0 then     --  (nothing of it is laid: what was brought for it goes back whole)
         for K in Item_Kind loop
            if K in Wood | Straw and then Hs.Lying (K) > 0 then
               Supply (K, Hs.Lying (K) / Blocks_Per (K), Back);
               Hs.Lying (K) := Hs.Lying (K) - Back * Blocks_Per (K);
            end if;
         end loop;
         Remove_House (H);
         return;
      end if;
      Set_Places (Hs.Zone);
   end Take_Down;

   procedure Begin_At (Z : Positive) is
      G   : CB.House;
      Mid : Vec3;
      Ok  : Boolean;
   begin
      Refused := Nothing_Amiss;
      if not Granary_On then
         Refused := Held_Off;
      elsif Z <= N_Zones and then Of_Zone (Z) > 0 and then not Zones (Z).Leaving then
         if Houses (Of_Zone (Z)).Raze then     --  (the order to take it down taken back, whatever the lot is for now)
            Take_Down (Of_Zone (Z), False);
         else
            Refused := Stands_There;
         end if;
      elsif Z > N_Zones or else Zones (Z).Kind /= Stockpile_Zone or else Zones (Z).N = 0 or else Zones (Z).Yard
        or else Zones (Z).Purpose /= Farmstead or else Zones (Z).Leaving
      then
         Refused := Not_A_Farmstead;
      elsif not Zones (Z).Placed then
         Refused := Not_Whole;
      elsif N_Houses >= Max_Houses then
         Refused := Houses_Full;
      elsif (for some C in 1 .. N_Cells => Cells (C).Zone = Z and then Cell_To_Make (C)) then
         Refused := Not_Made;
      else
         Choose (Z, Mid, Ok);
         if Ok then
            Set_Out (Mid, Zone_Frame (Z).Nx, Zone_Frame (Z).Ny, G, Ok);
         end if;
         if not Ok then
            Refused := No_Spot;
            return;
         end if;
         N_Houses := N_Houses + 1;
         --  (the lots laid out for housing yet to come give way: the two together are never more than fit)
         N_Lots := Natural'Min (N_Lots, Max_Houses - N_Houses);
         Houses (N_Houses) :=
           (Zone => Z, Seed => Castle.Hash.Hash_2 (Band_Seed, 6_011, Z), F => G, others => <>);
         Lvl_House (N_Houses) := (others => <>);
         Houses (N_Houses).F.Gable_Courses := Course_Gables (G);
         Measure_House (N_Houses);
         Set_Places (Z);
         Loose_Timber.Mark (Z);                --  (logs that fell on the lot are cleared off it, as when it was put down)
      end if;
   end Begin_At;

   ------------------------------------------------------------------ its ground

   --  (P within a third of a metre of where its walls are to stand)
   function Too_Near (H : Positive; P : Vec3) return Boolean is
     (Under_It (H, P, Out_B => 1.3) and then abs (P.Z - Pad_Z (Houses (H).F)) < 1.75);

   function Ground (H : Positive) return Ground_State is
      Z : constant Natural := Houses (H).Zone;
   begin
      for C in 1 .. N_Cells loop
         if Cells (C).Zone = Z and then Shuts (C) then
            if Cells (C).Count > 0 or else Cells (C).Incoming > 0 or else Cells (C).Outgoing > 0
              or else Under_Cart (C)
              or else (for some J in 1 .. N_Members =>
                         not Band (J).Is_Dead and then (Band (J).Cell = C or else Band (J).Cell2 = C))
            then
               return Goods_Lie;
            elsif Cell_Has_Trunk (C) or else Cell_To_Make (C) then
               return Not_Level;
            end if;
         end if;
      end loop;
      --  (logs where they fell, and a deer where it was brought down, wait for whoever carries them off)
      if (for some K in 1 .. N_Piles => Piles (K).Count > 0 and then Under_It (H, Piles (K).Centre, Out_B => 2.5))
        or else (for some C of Carcasses (1 .. N_Carcasses) =>
                   C.Used and then C.Lying and then Under_It (H, C.Centre, Out_B => 4.0 * Carcass_Radius))
      then
         return Goods_Lie;
      end if;
      return (if (for some J in 1 .. N_Members => not Band (J).Is_Dead and then Too_Near (H, Band (J).Pos))
              then Someone_There else Free);
   end Ground;

   function Being_Cleared (H : Positive) return Boolean is
     (Is_Granary (Houses (H).F) and then not Houses (H).Built
      and then (not Houses (H).Pad_Done or else (Houses (H).Raze and then Houses (H).Placed = Houses (H).Total))
      and then Ground (H) = Goods_Lie);

   --  Whoever stands idle where its floor goes is sent out before it, clear of one another; whoever is passing
   --  is waited for.
   procedure Send_Off (H : Positive) is
   begin
      for J in 1 .. N_Members loop
         declare
            M : Member renames Band (J);
         begin
            if not M.Is_Dead and then M.State = Idle and then Too_Near (H, M.Pos)
              and then Route_To (M, Drawn_Point (Houses (H).F, 0.5 + 4.0 * Float (J mod 4), -4.0), 1.5)
            then
               M.State := Strolling;
            end if;
         end;
      end loop;
   end Send_Off;

   procedure Mark_Out (H : Positive) is
   begin
      Read_Zone_Ground (Houses (H).Zone);      --  (as it lies, before anything stands on it)
      Houses (H).Pad_Done := True;
      Houses (H).Lying (Stone) := 0;
      Note_Stone (H, 0);
      Walk_Drawn;                              --  (the ways are looked over now: a save before the next step has it)
   end Mark_Out;

   procedure Cut_Growth (H : Positive) is
      F  : CB.House renames Houses (H).F;
      Bx : constant Frame_Box := Drawn_Box (F, 1.0);
   begin
      for U in Integer'Min (-1, Bx.U0) .. Integer'Max (F.W, Bx.U1) loop
         for V in Integer'Min (-1, Bx.V0) .. Integer'Max (F.D, Bx.V1) loop
            if (U in -1 .. F.W and then V in -1 .. F.D) or else Under_Drawn (F, Float (U), Float (V), 1.0) then
               declare
                  X : constant Integer := H_X (F, U, V);
                  Y : constant Integer := H_Y (F, U, V);
               begin
                  Cut_Plants (X, Y, F.Pad - 1);
                  Clear_Over (X, Y, F.Pad - 1);
                  for Zb in F.Pad .. House_Top (F) loop
                     if Mat (X, Y, Zb) in Crown | Trunk then
                        Write_Src (X, Y, Zb, Air_Block);
                     end if;
                  end loop;
               end;
            end if;
         end loop;
      end loop;
   end Cut_Growth;

   --  A block column its own blocks stand in (as they stand, not as they are drawn).  Its posts are logs, as a
   --  tree's trunk is, and stand on the ground of a lot that is looked over for trees.
   function On_Block (X, Y : Integer) return Boolean is
     (for some H in 1 .. N_Houses =>
        Is_Granary (Houses (H).F) and then Houses (H).Placed > 0
        and then H_U (Houses (H).F, X, Y) in 0 .. Houses (H).F.W - 1
        and then H_V (Houses (H).F, X, Y) in 0 .. Houses (H).F.D - 1);

   function View (Z : Positive) return Granary_View is
      H : constant Natural := Of_Zone (Z);
      V : Granary_View := (House => H, others => <>);
      Lies : Boolean := False;                 --  something on a place that is to be clear
   begin
      if H = 0 then
         return V;
      end if;
      for C in 1 .. N_Cells loop
         if Cells (C).Zone = Z and then not Cells (C).Overflow then
            declare
               Cl : Cell renames Cells (C);
            begin
               if Cl.Fit = Crib then
                  V.Places := V.Places + 1;
                  if Cl.Count > 0 then
                     V.Taken := V.Taken + 1;
                     V.Holds (Cl.Kind) := V.Holds (Cl.Kind) + Cl.Count;
                  end if;
               end if;
               if not Houses (H).Built and then Cl.Count > 0 and then Shuts (C) then
                  Lies := True;
                  --  (reckoned as whoever is to clear it does, the stores' last empty places kept for loads in hand)
                  V.Stuck := V.Stuck or else (Cl.Count > Cl.Outgoing and then Ordinary_Loads (Cl.Kind) = 0);
               end if;
            end;
         end if;
      end loop;
      V.Stage := (if Houses (H).Built then In_Use
                  elsif Houses (H).Raze then (if Lies then Emptying else Coming_Down)
                  elsif Houses (H).Pad_Done then Raising else Clearing);
      return V;
   end View;

   ------------------------------------------------------------------ as it is saved

   function Present return Boolean is (for some H in 1 .. N_Houses => Is_Granary (Houses (H).F));

   function Valid return Boolean is
      function Good_House (H : Positive) return Boolean is
         Hs : House_Rec renames Houses (H);
      begin
         return Hs.Zone in 1 .. N_Zones and then Zones (Hs.Zone).Kind = Stockpile_Zone and then Zones (Hs.Zone).N > 0
           and then not Zones (Hs.Zone).Yard and then Of_Zone (Hs.Zone) = H
           and then not Has_Residents (H) and then not Hs.Bed and then not Hs.Second_Bed
           and then not (Hs.Built and then Hs.Raze);
      end Good_House;
      --  Its own places are on its floor from when it stands until it is gone, and hold what each is for.
      function Good_Place (C : Positive) return Boolean is
         Cl : Cell renames Cells (C);
         H  : constant Natural := (if Cl.Overflow then 0 else Of_Zone (Cl.Zone));
      begin
         return (if Cl.Fit = Crib
                 then H > 0 and then Its_Own (H, C) and then Cl.Kind in Nothing | Grain | Seed_Grain | Vegetable_Seed
                      and then (Cl.Kind = Nothing or else Cl.Kind = Kept_For (C))
                      and then (Houses (H).Built or else Cl.Closed)
                 else H = 0 or else not Houses (H).Built or else not Its_Own (H, C));
      end Good_Place;
   begin
      return (for all H in 1 .. N_Houses => not Is_Granary (Houses (H).F) or else Good_House (H))
        and then (for all C in 1 .. N_Cells => Good_Place (C));
   end Valid;

   ------------------------------------------------------------------ as it is walked round and supplied

   function Footprint (H : Positive) return Castle.Nav.Kept_Corners is
      F  : CB.House renames Houses (H).F;
      U1 : constant Float := Float (F.W) - 0.5;
      V1 : constant Float := Float (F.D) - 0.5;
   begin
      return [Drawn_Point (F, -0.5, -0.5), Drawn_Point (F, U1, -0.5), Drawn_Point (F, U1, V1), Drawn_Point (F, -0.5, V1)];
   end Footprint;

   --  Its logs and its straw lie side by side in its yard, past the hatch from where the ladder stands: the
   --  way along the front between them and the wall is open.
   function Stack (H : Positive; Kind : Castle.Piles.Goods) return Castle.Piles.Bed is
      F    : CB.House renames Houses (H).F;
      U    : constant Float := (case Kind is when Castle.Piles.Logs => Hi_U - 4.0, when others => Hi_U);
      C    : constant Vec3 := Drawn_Point (F, U, Yard_V);
      Into : constant Vec3 := Normalize (Drawn_Point (F, U, Yard_V + 1.0) - C);
   begin
      return (Centre => C, Turn => Arctan (Into.Y, Into.X), Length => 0.72, Width => 0.72, Sheltered => False);
   end Stack;

end Granaries;
