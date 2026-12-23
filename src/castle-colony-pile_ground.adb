separate (Castle.Colony)
package body Pile_Ground is
   --  What a block column of a stockpile's ground is to the level it is to
   --  have (Flatten_Pile, below; Level_Places): there already; to be cut or
   --  filled; to be left until a trunk on it or the cart over it is gone;
   --  or left for good (further off than Flat_Most_B, something laid or
   --  built on top, water in what would be moved or beside it, something
   --  standing where the earth would go).
   --
   --  The land is cut or filled whatever it is made of: earth, rock, a
   --  boulder, ore at the surface.  (Left as it lay, a boulder stood in the
   --  floor on a plinth of its own earth, the places over it closed, and
   --  where the band then prised its stone off the earth under it stood
   --  bare over the floor or in a hole of it; and a meadow of bog iron,
   --  three block columns in ten at the reference stake, left as many of a
   --  stockpile's columns unmoved: 2026-11-23, the fourteen awkward sites.)
   subtype Of_The_Land is Material
     with Static_Predicate =>
       Of_The_Land in Bedrock | Granite | Limestone | Sandstone | Dirt | Grass | Sand | Gravel | Clay
                    | Coal | Iron_Ore | Bog_Iron | Silver_Ore | Gold_Ore | Rock_Salt | Placer_Gravel
                    | Boulder | Footpath | Deep;
   --  What lies on top of a block column brought to the level: what lay on
   --  top of it before (turf stays turf, rock rock), but no boulder: a
   --  boulder's block in the floor would be prised out of it for its stone,
   --  and leave a hole under what is stored there.
   function Flat_Top (Was : Material) return Material is (if Was in Boulder | Deep then Dirt else Was);
   function Flat_Kind (X, Y, Top, Level : Integer) return Flat_Column is
      Lo : constant Integer := Integer'Min (Top, Level);
      Hi : constant Integer := Integer'Max (Top, Level);
   begin
      if Top < 0 then
         return No_Ground;
      elsif (for some Z in Lo + 1 .. Hi + 2 => Mat (X, Y, Z) in Trunk) and then not Granaries.On_Block (X, Y) then
         --  (a trunk is rooted two blocks into the ground: the earth under one may lie at the level
         --  already, and comes up again to where the land lay when its stump is taken out)
         return Trunk_On;
      elsif Top = Level then
         return At_Level;
      elsif Cart_On_Block (X, Y, Margin => 4) then
         --  (before what follows: the cart's own bed stands where the earth would go, and a block
         --  column that waits for the cart is not one left for good)
         return Cart_On;
      elsif abs (Top - Level) > Flat_Most_B then
         return Too_Far;
      elsif Mat (X, Y, Top) not in Of_The_Land then
         return Not_Earth;
      elsif (for some Z in Lo + 1 .. Hi + 2 => Class_Of (Mat (X, Y, Z)) = Liquid) then
         return Water_In;
      elsif Level > Top
        and then (for some Z in Top + 1 .. Level + 1 =>
                    Mat (X, Y, Z) not in Air | Tall_Grass | Wild_Grain | Wild_Vegetables | Crown)
      then
         return Thing_Over;            --  (something stands where the earth would go; leaves are lopped)
      elsif Level < Top
        and then (for some Z in Level + 1 .. Top + 2 =>
                    Class_Of (Mat (X + 1, Y, Z)) = Liquid or else Class_Of (Mat (X - 1, Y, Z)) = Liquid
                    or else Class_Of (Mat (X, Y + 1, Z)) = Liquid or else Class_Of (Mat (X, Y - 1, Z)) = Liquid)
      then
         return Water_By;              --  (water stands beside it, higher than it would be cut to: its bank is left)
      else
         return To_Move;
      end if;
   end Flat_Kind;
   --  (the spec, "A stockpile's ground is made level by the band")  What is left for the band at a block column
   --  whose ground's top is Top: it is to be cut or filled, as it reads once a bush over it is lifted off (one to
   --  be filled under a block of a bush reads Thing_Over with the bush on it), or it lies at the level with a
   --  boulder's block for its top.
   function Flat_To_Make (X, Y, Top, Level : Integer) return Boolean is
      K : constant Flat_Column := Flat_Kind (X, Y, Top, Level);
   begin
      return K = To_Move or else (K = At_Level and then Mat (X, Y, Top) /= Flat_Top (Mat (X, Y, Top)))
        or else (K = Thing_Over
                 and then (for all Row in Top + 1 .. Level + 1 =>
                             Mat (X, Y, Row) in Air | Tall_Grass | Wild_Grain | Wild_Vegetables | Crown | Berry_Bush | Bare_Bush));
   end Flat_To_Make;

   --  Whoever and whatever is on zone Z's ground stands or lies on it as it
   --  is now, up or down (a stockpile made one level under them: as far as
   --  Flat_Most_B): the living that stand there, where there is room to
   --  stand; logs and a deer lying there.  And every way being walked is
   --  found again (it was planned over the ground as it lay).
   procedure Settle_On (Z : Positive) is
      function Ground_M (P : Vec3; Found : out Boolean) return Float is
         X : constant Integer := B (P.X);
         Y : constant Integer := B (P.Y);
         T : Integer;
      begin
         Found := False;
         if Zone_Of_Block (X, Y) /= Z then
            return P.Z;
         end if;
         T := Top_By (X, Y, B (P.Z + 0.01) - 1);
         if T < 0 or else abs (Float (T + 1) * 0.25 - P.Z) > Float (Flat_Most_B) * 0.25 + 0.01
           or else (for some Up in 1 .. Castle.Nav.Head_B => Class_Of (Mat (X, Y, T + Up)) = Solid)
         then
            return P.Z;
         end if;
         Found := True;
         return Float (T + 1) * 0.25;
      end Ground_M;
      Found : Boolean;
      Zm    : Float;
   begin
      for J in 1 .. N_Members loop
         if not Band (J).Is_Dead then
            Zm := Ground_M (Band (J).Pos, Found);
            if Found and then abs (Zm - Band (J).Pos.Z) > 0.01 then
               Band (J).Pos.Z := Zm;
               Band (J).Prev.Z := Zm;
            end if;
            if Band (J).Route.N >= 2 and then Band (J).Leg < Band (J).Route.N then
               Band (J).Replan := True;
               Flat_Replan_N := Flat_Replan_N + 1;
            end if;
         end if;
      end loop;
      for P in 1 .. N_Piles loop
         if Piles (P).Count > 0 then
            Zm := Ground_M (Piles (P).Centre, Found);
            if Found then
               Piles (P).Centre.Z := Zm;
            end if;
         end if;
      end loop;
      for K in 1 .. N_Carcasses loop
         if Carcasses (K).Used and then Carcasses (K).Lying then
            Zm := Ground_M (Carcasses (K).Centre, Found);
            if Found then
               Carcasses (K).Centre.Z := Zm;
            end if;
         end if;
      end loop;
   end Settle_On;

   procedure Level_Places is
      Touched : array (1 .. Max_Zones) of Boolean := [others => False];
      Any     : Boolean := False;
   begin
      if not Place_Level_On then
         return;
      end if;
      --  (a cart in tow: a stockpile made one level that it was lifted off is made level where
      --  it stood.  That ground waited for the cart to go, and no place lies on it to do it: a
      --  place is not planned where a cart stands.  Left, it was the land as it lay in a floor
      --  cut or filled round it: a hollow as deep as the fill, which a serf drops into and does
      --  not climb out of.  By where it was lifted from, which is saved for every cart: a run
      --  loaded while it is in tow does the same.  Every cart's since 2026-12-11: Flat_Kind waits
      --  for any cart, and the lord's alone was looked at here, so the kit cart's ground waited
      --  for good)
      if Flat_On and then (for some K in 1 .. N_Carts => Carts (K).Towed) then
         declare
            --  (the block columns its bed stood in are nobody's: the stockpiles round them; each looked
            --  at once a second, however many carts were lifted off it)
            Seen : array (1 .. Max_Zones) of Boolean := [others => False];
            Zc   : Natural;
         begin
            for K in 1 .. N_Carts loop
               if Carts (K).Towed then
                  for Dx in -10 .. 10 loop
                     for Dy in -10 .. 10 loop
                        Zc := Zone_Of_Block (B (Carts (K).From.X) + Dx, B (Carts (K).From.Y) + Dy);
                        if Zc in 1 .. N_Zones and then not Seen (Zc) then
                           Seen (Zc) := True;
                           if Zones (Zc).Kind = Stockpile_Zone and then not Zones (Zc).Yard then
                              Flatten_Pile (Zc, Again => True);
                           end if;
                        end if;
                     end loop;
                  end loop;
               end if;
            end loop;
         end;
      end if;
      for C in 1 .. N_Cells loop
         declare
            Cl : Cell renames Cells (C);
         begin
            --  (not where the band makes a stockpile's ground level, Set_Pile_Labour: nothing of it is moved
            --  here; a place whose square metre is not at the level is closed until a bout has made it so)
            if not Cl.Level_Ok and then Cl.Fit = Ground and then not Cl.Closed and then not Ground_By_Band
              and then (Cl.Count > 0 or else Cl.Incoming > 0 or else (Flat_On and then not Cl.Overflow))
              and then Cl.Zone in 1 .. N_Zones and then Zones (Cl.Zone).Kind = Stockpile_Zone and then not Zones (Cl.Zone).Yard
              and then (Flat_On or else not Under_Cart (C))
            then
               --  (a stockpile one level: each block column says for itself whether the cart is on
               --  it (Flat_Kind, Cart_On), so a place the cart reaches is not left out whole.  Not
               --  proved by cutting: the sixty-four block columns left where the cart had stood
               --  were mended by the making level while it is in tow, above, not by this)
               declare
                  T  : constant Float := Zones (Cl.Zone).Turn;
                  Cs : constant Float := Cos (T);
                  Sn : constant Float := Sin (T);
                  Zr : constant Integer := B (Cl.Centre.Z + 0.01) - 1;       --  the row its ground's top is to be
                  Moved : Natural := 0;
                  Waiting : Boolean := False;     --  (Flat_On: a block column of it has a trunk in the way still)
               begin
                  for Bx in B (Cl.Centre.X - 0.75) .. B (Cl.Centre.X + 0.75) loop
                     for By in B (Cl.Centre.Y - 0.75) .. B (Cl.Centre.Y + 0.75) loop
                        declare
                           Dx : constant Float := (Float (Bx) + 0.5) * 0.25 - Cl.Centre.X;
                           Dy : constant Float := (Float (By) + 0.5) * 0.25 - Cl.Centre.Y;
                        begin
                           if abs (Dx * Cs + Dy * Sn) < 0.5 and then abs (Dy * Cs - Dx * Sn) < 0.5
                             and then Zone_Of_Block (Bx, By) = Cl.Zone
                           then
                              declare
                                 Top : constant Integer := Top_By (Bx, By, Zr);
                              begin
                                 if Top >= 0 and then Top /= Zr
                                   and then
                                     (if Flat_On then Flat_Kind (Bx, By, Top, Zr) = To_Move
                                      else abs (Top - Zr) <= Place_Level_B
                                        and then Mat (Bx, By, Top) in Grass | Dirt | Sand | Gravel | Clay | Footpath
                                        and then (for all Z in Integer'Min (Top, Zr) + 1 .. Integer'Max (Top, Zr) + 2 =>
                                                    Class_Of (Mat (Bx, By, Z)) /= Liquid
                                                    and then Mat (Bx, By, Z) not in Trunk))
                                 then
                                    declare
                                       Was : constant Material :=
                                         (if Flat_On then Flat_Top (Mat (Bx, By, Top)) else Mat (Bx, By, Top));
                                    begin
                                       Cut_Plants (Bx, By, Top);
                                       for Z in reverse Zr + 1 .. Top loop
                                          Write_Src (Bx, By, Z, Air_Block);
                                       end loop;
                                       for Z in Top .. Zr - 1 loop
                                          Write_Src (Bx, By, Z, (Mat => Dirt, State => 0));
                                       end loop;
                                       Write_Src (Bx, By, Zr, (Mat => Was, State => 0));
                                       Moved := Moved + abs (Top - Zr);
                                    end;
                                 elsif Flat_On and then Flat_Kind (Bx, By, Top, Zr) in Flat_Waits then
                                    Waiting := True;
                                 end if;
                              end;
                           end if;
                        end;
                     end loop;
                  end loop;
                  --  (a place with a trunk still on a column of it is looked at again once the trunk is
                  --  gone: its neighbour's tree, felled and its stump taken out, leaves earth to the
                  --  height the land had.  Looked at once and never again, three block columns stood two
                  --  blocks over a stockpile made one level, and a run loaded before the felling made
                  --  them level where the straight run did not: tools/square_sites.sh, 2026-11-23.)
                  Cl.Level_Ok := not Waiting;
                  if Moved > 0 then
                     Places_Level_N := Places_Level_N + 1;
                     Place_Blocks_N := Place_Blocks_N + Moved;
                     Ground_Once_N := Ground_Once_N + Moved;        --  (by nobody)
                     Touched (Cl.Zone) := True;
                     Any := True;
                  end if;
               end;
            end if;
         end;
      end loop;
      if Any then
         for Z in 1 .. N_Zones loop
            if Touched (Z) then
               Read_Zone_Ground (Z);
            end if;
         end loop;
         --  (whoever stands still on a place just filled in stands on it)
         for J in 1 .. N_Members loop
            declare
               O  : Member renames Band (J);
               X  : constant Integer := B (O.Pos.X);
               Y  : constant Integer := B (O.Pos.Y);
               Zf : constant Integer := B (O.Pos.Z + 0.01);
            begin
               if not O.Is_Dead and then O.Stage_Tick = 0
                 and then abs (O.Pos.X - O.Prev.X) + abs (O.Pos.Y - O.Prev.Y) < 0.001
                 and then Zone_Of_Block (X, Y) in 1 .. N_Zones and then Touched (Zone_Of_Block (X, Y))
                 and then Class_Of (Mat (X, Y, Zf)) = Solid and then Class_Of (Mat (X, Y, Zf + 1)) /= Solid
                 and then Class_Of (Mat (X, Y, Zf + 2)) /= Solid
               then
                  O.Pos.Z := Float (Zf + 1) * 0.25;
                  O.Prev := O.Pos;
               end if;
            end;
         end loop;
         if Flat_On then                       --  (and, with a stockpile one level, whatever it took: Settle_On)
            for Z in 1 .. N_Zones loop
               if Touched (Z) then
                  Settle_On (Z);
               end if;
            end loop;
         end if;
      end if;
   end Level_Places;

   --  The row most of stockpile Z's ground places lie on (-1: fewer than three in four of them on one): the
   --  level of a stockpile made one level, as its places keep it (they are saved; nothing else of the level
   --  is).  Flatten_Pile's reading of one made level before, and the floor its banks are walled to
   --  (Zone_Floor, Set_Pile_Walls).
   function Pile_Level (Z : Positive) return Integer is
      Best, Best_N, Total : Integer := 0;
   begin
      for C in 1 .. N_Cells loop
         if Cells (C).Zone = Z and then not Cells (C).Overflow and then Cells (C).Fit = Ground then
            Total := Total + 1;
            declare
               Row : constant Integer := B (Cells (C).Centre.Z + 0.01) - 1;
               N   : Natural := 0;
            begin
               if Row /= Best then
                  for D in 1 .. N_Cells loop
                     if Cells (D).Zone = Z and then not Cells (D).Overflow and then Cells (D).Fit = Ground
                       and then B (Cells (D).Centre.Z + 0.01) - 1 = Row
                     then
                        N := N + 1;
                     end if;
                  end loop;
                  if N > Best_N then
                     Best := Row;
                     Best_N := N;
                  end if;
               end if;
            end;
         end if;
      end loop;
      Total := 0;
      Best_N := 0;
      for C in 1 .. N_Cells loop
         if Cells (C).Zone = Z and then not Cells (C).Overflow and then Cells (C).Fit = Ground then
            Total := Total + 1;
            if B (Cells (C).Centre.Z + 0.01) - 1 = Best then
               Best_N := Best_N + 1;
            end if;
         end if;
      end loop;
      return (if Total > 0 and then Best_N * 4 >= Total * 3 then Best else -1);
   end Pile_Level;

   --  Again: it was made one level before, and what could not be moved then
   --  is looked at anew (a tree that stood in it is felled, stump and roots):
   --  at the level its places have (most of them one height, or it is no
   --  stockpile made one level and nothing is done).  The first time: at
   --  Read_Row where the caller read it (a stockpile put down whole, at its
   --  front path: Front_Level, in Place_Box), else at the middle of its
   --  ground beside a path, as it always was.
   procedure Flatten_Pile (Z : Positive; Again : Boolean := False; Read_Row : Integer := -1;
                           Read_As : Flat_Reading := Front_Row; Mode : Flat_Mode := Flat_Put; Who : Natural := 0) is
      Zn : Zone_Rec renames Zones (Z);
      function Mid (K : Integer) return Float is ((Float (K) + 0.5) * 0.25);
      --  (the band's to make level: nothing of it is moved but in a bout, Set_Pile_Labour)
      By_Band : constant Boolean := Ground_By_Band and then not Ground_Now;
      --  (looked at after it was put down: at the level its places have)
      Later : constant Boolean := Again or else Mode /= Flat_Put;
      --  (the row most of its places lie on: Pile_Level)
      Level_Had : constant Integer := (if Later and then Flat_On then Pile_Level (Z) else -1);
   begin
      Flat_Res := (others => 0);
      if not Flat_On or else Zn.Kind /= Stockpile_Zone or else Zn.Yard or else Zn.N = 0
        or else (Later and then Level_Had < 0) or else (Mode /= Flat_Put and then not By_Band)
        or else (Mode = Flat_Bout and then Who not in 1 .. N_Members)
      then
         return;
      end if;
      Measure_Zone (Z);
      declare
         --  The block columns round its ground, counted from 0, a column's margin all round.  Each
         --  is its ground, or can be reached from outside it without crossing its ground, or is an
         --  island in it: ground the zoning left out (a bush stands on it, a ledge cut it off).  An
         --  island left as it lay under a floor filled in round it is a pit a serf walks into and
         --  not out of (a gatherer starved in one, by a bush, at the square in the wood): so an
         --  island's earth is brought to the level too, and a bush on it goes with its ground.
         Gx0 : constant Integer := Zn.Bx0 - 1;
         Gy0 : constant Integer := Zn.By0 - 1;
         W   : constant Integer := Zn.Bx1 - Zn.Bx0 + 3;
         H   : constant Integer := Zn.By1 - Zn.By0 + 3;
         type Column_Is is (Unseen, Outside, Its_Ground, Island);
         type Kind_Grid is array (0 .. W - 1, 0 .. H - 1) of Column_Is;
         type Row_Grid is array (0 .. W - 1, 0 .. H - 1) of Integer;
         type Kind_Grid_Access is access Kind_Grid;
         type Row_Grid_Access is access Row_Grid;
         procedure Free is new Ada.Unchecked_Deallocation (Kind_Grid, Kind_Grid_Access);
         procedure Free is new Ada.Unchecked_Deallocation (Row_Grid, Row_Grid_Access);
         Whose : Kind_Grid_Access := new Kind_Grid'(others => (others => Unseen));
         Was   : Row_Grid_Access := new Row_Grid'(others => (others => -1));     --  each column's ground top before,
         Now   : Row_Grid_Access := new Row_Grid'(others => (others => -1));     --  and after
         Lo, Hi : Integer;
         Level  : Integer;
         Note   : Flat_Note := (Zone => Z, others => <>);
         --  the bushes lifted off it while its ground is moved: each block, where it stood and what it is
         --  (Bush 0: of a bush on no list, Lift_Unlisted)
         type Lifted is record
            Bush, Index : Natural := 0;
            P  : Block_Pos;
            Bl : Block := Air_Block;
         end record;
         Max_Lifted : constant := 3_200;
         type Lifted_List is array (1 .. Max_Lifted) of Lifted;
         type Lifted_Access is access Lifted_List;
         procedure Free is new Ada.Unchecked_Deallocation (Lifted_List, Lifted_Access);
         Lift   : Lifted_Access := new Lifted_List;
         N_Lift : Natural := 0;
         function In_Grid (X, Y : Integer) return Boolean is (X - Gx0 in 0 .. W - 1 and then Y - Gy0 in 0 .. H - 1);
         --  the top of the ground at a column, looked for from well over its ground's highest
         --  (never a bush's own block: so it reads the same with the bushes on it and lifted off)
         function Top_From_Above (X, Y : Integer) return Integer is
         begin
            for Row in reverse Integer'Max (1, Lo - 2 * Flat_Most_B) .. Hi + Flat_Most_B + 2 loop
               if Is_Ground (Mat (X, Y, Row)) and then Mat (X, Y, Row) not in Berry_Bush | Bare_Bush then
                  return Row;
               end if;
            end loop;
            return -1;
         end Top_From_Above;
         --  Whether anything of it is to move at level Lv: a block column of its ground or of an island
         --  of it still to make level (Flat_To_Make).  Lifted: as it is once its bushes are lifted off (a
         --  column to be filled under a block of a bush reads Thing_Over with the bush on it, and is
         --  filled once the bush is lifted: so it is something to move)
         function To_Do_At (Lv : Integer; Lifted : Boolean) return Boolean is
         begin
            for I in 0 .. W - 1 loop
               for J in 0 .. H - 1 loop
                  if Whose (I, J) in Its_Ground | Island then
                     declare
                        X : constant Integer := Gx0 + I;
                        Y : constant Integer := Gy0 + J;
                        T : constant Integer := (if Whose (I, J) = Island then Top_From_Above (X, Y) else Was (I, J));
                     begin
                        if Flat_To_Make (X, Y, T, Lv) and then (Lifted or else Flat_Kind (X, Y, T, Lv) /= Thing_Over) then
                           return True;
                        end if;
                     end;
                  end if;
               end loop;
            end loop;
            return False;
         end To_Do_At;
         Moves : Boolean := True;      --  (the first time: anything of it is to move at its level)
         --  (the band's to make, and put down or looked at anew: its places' heights and what is closed, no more)
         Plan_Only : constant Boolean := By_Band and then Mode = Flat_Put;
         --  (a bout: the block columns it makes level, each taken to lie at the level from when it is chosen)
         type Flag_Grid is array (0 .. W - 1, 0 .. H - 1) of Boolean;
         type Flag_Grid_Access is access Flag_Grid;
         procedure Free is new Ada.Unchecked_Deallocation (Flag_Grid, Flag_Grid_Access);
         Chosen : Flag_Grid_Access := (if Mode = Flat_Bout then new Flag_Grid'(others => (others => False)) else null);
         Sim_Level : Integer := -1;
         --  (the top of the ground at a column of the grid: its own ground's as Now has it, anything else's read
         --  from the world, under whatever bush stands there)
         function Top_Of (I, J : Integer) return Integer is
           (if Chosen /= null and then Chosen (I, J) then Sim_Level
            elsif Whose (I, J) = Its_Ground then Now (I, J)
            else Top_From_Above (Gx0 + I, Gy0 + J));
         function Top_Beside (I, J : Integer) return Integer is
           (if I in 0 .. W - 1 and then J in 0 .. H - 1 then Top_Of (I, J) else Top_From_Above (Gx0 + I, Gy0 + J));
         --  (a column of its ground or of an island of it still to make level at Lv: Flat_To_Make)
         function Make_At (I, J, Lv : Integer) return Boolean is
           (Whose (I, J) in Its_Ground | Island and then Flat_To_Make (Gx0 + I, Gy0 + J, Top_Of (I, J), Lv));
         function Left_At (Lv : Integer) return Natural is
            N : Natural := 0;
         begin
            for I in 0 .. W - 1 loop
               for J in 0 .. H - 1 loop
                  if Make_At (I, J, Lv) then
                     N := N + 1;
                  end if;
               end loop;
            end loop;
            return N;
         end Left_At;
         --  **Dug in from the open side** (the spec): a column to cut is ready once ground squarely beside it lies
         --  no more than a step over the level, one to fill once ground beside it lies no more than a step under
         --  it; one whose top alone is to change is.  So nobody digs itself into a pit or fills a pillar under
         --  itself.  (With no column of it ready, a knoll or a hollow in its middle, every one is: Any_Ready.)
         Side_I : constant array (1 .. 4) of Integer := [1, -1, 0, 0];
         Side_J : constant array (1 .. 4) of Integer := [0, 0, 1, -1];
         function Ready (I, J, Lv : Integer) return Boolean is
            T : constant Integer := Top_Of (I, J);
         begin
            if T = Lv then
               return True;
            end if;
            for D in 1 .. 4 loop
               declare
                  Nb : constant Integer := Top_Beside (I + Side_I (D), J + Side_J (D));
               begin
                  if Nb >= 0
                    and then (if T > Lv then Nb <= Lv + Castle.Nav.Climb_B else Nb >= Lv - Castle.Nav.Climb_B)
                  then
                     return True;
                  end if;
               end;
            end loop;
            return False;
         end Ready;
         function Any_Ready (Lv : Integer) return Boolean is
           (for some I in 0 .. W - 1 => (for some J in 0 .. H - 1 => Make_At (I, J, Lv) and then Ready (I, J, Lv)));
         --  What still stands of a bush over block column (X, Y), its ground's top at row T, once the listed
         --  bushes are off it.  Index_Stack looks over the walking map's floors alone, and a half metre with one
         --  column at the level and three two rows down has none: that part of a bush is on no list.  Left there,
         --  the column was still to make at every count and Thing_Over at every bout (1746 844, 2026-12-22).
         procedure Lift_Unlisted (X, Y, T : Integer) is
         begin
            for Row in T + 1 .. Integer'Max (T, Level) + 12 loop
               if Mat (X, Y, Row) in Berry_Bush | Bare_Bush and then N_Lift < Max_Lifted
                 and then not (Bush_Of.Contains (Key_Of (X, Y, Row))
                               and then Bushes (Bush_Of.Element (Key_Of (X, Y, Row))).N > 0)
               then
                  N_Lift := N_Lift + 1;
                  Lift (N_Lift) := (0, 0, (Integer_16 (X), Integer_16 (Y), Integer_16 (Row)), Read_Src (X, Y, Row));
                  Bush_Of.Exclude (Key_Of (X, Y, Row));
                  Write_One (X, Y, Row, Air_Block);
               end if;
            end loop;
         end Lift_Unlisted;
         procedure Free_All is
         begin
            Free (Whose);
            Free (Was);
            Free (Now);
            Free (Lift);
            Free (Chosen);
         end Free_All;
      begin
         --  its ground, and the rows its tops lie in
         Lo := Integer'Last;
         Hi := Integer'First;
         for K in Zn.First + 1 .. Zn.First + Zn.N loop
            for X in Integer (Runs (K).X0) .. Integer (Runs (K).X1) loop
               declare
                  Y : constant Integer := Integer (Runs (K).Y);
                  T : constant Integer := Top_By (X, Y, Integer (Runs (K).Z));
               begin
                  if In_Grid (X, Y) and then T >= 0 then
                     Whose (X - Gx0, Y - Gy0) := Its_Ground;
                     Was (X - Gx0, Y - Gy0) := T;
                     Now (X - Gx0, Y - Gy0) := T;
                     Lo := Integer'Min (Lo, T);
                     Hi := Integer'Max (Hi, T);
                  end if;
               end;
            end loop;
         end loop;
         if Lo > Hi then
            Free_All;
            return;
         end if;
         --  what can be reached from outside it (its margin is outside); the rest are islands
         declare
            type Spot is record
               I, J : Integer;
            end record;
            type Spot_List is array (1 .. W * H) of Spot;
            type Spot_Access is access Spot_List;
            procedure Free is new Ada.Unchecked_Deallocation (Spot_List, Spot_Access);
            Queue : Spot_Access := new Spot_List;
            Head, Tail : Natural := 0;
            procedure Reach (I, J : Integer) is
            begin
               if I in 0 .. W - 1 and then J in 0 .. H - 1 and then Whose (I, J) = Unseen then
                  Whose (I, J) := Outside;
                  Tail := Tail + 1;
                  Queue (Tail) := (I, J);
               end if;
            end Reach;
         begin
            for I in 0 .. W - 1 loop
               Reach (I, 0);
               Reach (I, H - 1);
            end loop;
            for J in 0 .. H - 1 loop
               Reach (0, J);
               Reach (W - 1, J);
            end loop;
            while Head < Tail loop
               Head := Head + 1;
               Reach (Queue (Head).I + 1, Queue (Head).J);
               Reach (Queue (Head).I - 1, Queue (Head).J);
               Reach (Queue (Head).I, Queue (Head).J + 1);
               Reach (Queue (Head).I, Queue (Head).J - 1);
            end loop;
            Free (Queue);
         end;
         for I in 0 .. W - 1 loop
            for J in 0 .. H - 1 loop
               if Whose (I, J) = Unseen then
                  --  (not a path's, another zone's or kept for the square's wall: those are left)
                  Whose (I, J) :=
                    (if On_Path (Mid (Gx0 + I), Mid (Gy0 + J)) or else Zone_Of_Block (Gx0 + I, Gy0 + J) /= 0
                       or else Strip_Kept (Gx0 + I, Gy0 + J)
                     then Outside else Island);
               end if;
            end loop;
         end loop;
         --  (and, of a stockpile that keeps a strip for its walls: ground of its own box the zoning left out that
         --  the outside reaches, a notch in its edge, is an island of it too and is brought to the level with the
         --  rest.  Its edge is its box's, and its wall stands in the strip beyond.  2026-12-12)
         if Zones (Z).Rim > 0 then
            for I in 0 .. W - 1 loop
               for J in 0 .. H - 1 loop
                  if Whose (I, J) = Outside and then In_Zone_Box (Z, Gx0 + I, Gy0 + J)
                    and then Zone_Of_Block (Gx0 + I, Gy0 + J) = 0 and then not On_Path (Mid (Gx0 + I), Mid (Gy0 + J))
                    and then not Square_Strip_Kept (Gx0 + I, Gy0 + J)
                  then
                     Whose (I, J) := Island;
                  end if;
               end loop;
            end loop;
         end if;
         --  (a count: nothing is touched.  What is left of it to make level; and, Who given, each column of
         --  that ready to be worked put on Flat_Ready's end, for Go_Pile_Ground to choose among)
         if Mode = Flat_Count then
            Flat_Res.Left := Left_At (Level_Had);
            if Who > 0 and then Flat_Res.Left > 0 then
               declare
                  Any : constant Boolean := Any_Ready (Level_Had);
               begin
                  for I in 0 .. W - 1 loop
                     for J in 0 .. H - 1 loop
                        if Flat_Ready_N < Max_Flat_Ready and then Make_At (I, J, Level_Had)
                          and then (Flat_List_All or else not Any or else Ready (I, J, Level_Had))
                          and then not Waiting_For_Clearance ((Mid (Gx0 + I), Mid (Gy0 + J), 0.0), 0.2)
                        then
                           Flat_Ready_N := Flat_Ready_N + 1;
                           Flat_Ready (Flat_Ready_N) :=
                             (Gx0 + I, Gy0 + J, Z, Level_Had, Top_Of (I, J), Whose (I, J) = Island);
                        end if;
                     end loop;
                  end loop;
               end;
            end if;
            Free_All;
            return;
         end if;
         --  (looked at anew, and nothing of it to move: nothing is touched.  It is asked every
         --  second while the cart is in tow: no bush is lifted and put back, no way found again.  The band's to
         --  make: ground under a bush is something to move, by an order on the spot, Ground_Now, as by a bout)
         if Again and then Mode = Flat_Put and then not To_Do_At (Level_Had, Lifted => Ground_By_Band) then
            Free_All;
            return;
         end if;
         --  the level: the middle one of its ground's tops beside a path (the lower of two), else of all;
         --  or the row the caller read (a stockpile put down whole: at its front path, by its frame)
         declare
            All_N, Front_N : array (Lo .. Hi) of Natural := [others => 0];
            N_All, N_Front : Natural := 0;
         begin
            for I in 0 .. W - 1 loop
               for J in 0 .. H - 1 loop
                  if Whose (I, J) = Its_Ground then
                     declare
                        X : constant Integer := Gx0 + I;
                        Y : constant Integer := Gy0 + J;
                     begin
                        All_N (Was (I, J)) := All_N (Was (I, J)) + 1;
                        N_All := N_All + 1;
                        if On_Path (Mid (X + 1), Mid (Y)) or else On_Path (Mid (X - 1), Mid (Y))
                          or else On_Path (Mid (X), Mid (Y + 1)) or else On_Path (Mid (X), Mid (Y - 1))
                        then
                           Front_N (Was (I, J)) := Front_N (Was (I, J)) + 1;
                           N_Front := N_Front + 1;
                        end if;
                     end;
                  end if;
               end loop;
            end loop;
            declare
               Want : constant Natural := ((if N_Front > 0 then N_Front else N_All) + 1) / 2;
               Seen : Natural := 0;
            begin
               Level := Lo;
               for Row in Lo .. Hi loop
                  Seen := Seen + (if N_Front > 0 then Front_N (Row) else All_N (Row));
                  if Seen >= Want then
                     Level := Row;
                     exit;
                  end if;
               end loop;
            end;
            Note.By_Path := N_Front > 0;
            Note.Reading := (if N_Front > 0 then Beside_Path else All_Ground);
            if Later then
               Level := Level_Had;
            elsif Read_Row >= 0 then
               Level := Read_Row;
               Note.By_Path := True;
               Note.Reading := Read_As;
            end if;
            Note.Level_M := Float (Level + 1) * 0.25;
            Note.Columns := N_All;
         end;
         --  (put down, and nothing of it to move at its level, its bushes lifted or not: nothing is touched
         --  but its places' heights, and its note.  Until 2026-12-11 a stockpile put down on level ground had
         --  its bushes' blocks lifted and put back, the stacks round it looked through before their time and
         --  every walker of the band find its way again: a run with the rule parted from one without it)
         if Mode = Flat_Bout then
            --  the columns of this bout: still to make, ready, within its reach across the ground, nobody
            --  walking over them; the nearest first, Pile_Bout_B at the most, each taken to lie at the level
            --  from when it is chosen (what it opens is ready for the next of the same bout)
            declare
               Wm    : Member renames Band (Who);
               Reach : constant Float := Build_Reach_M + Reach_Slack_M;
               Any   : constant Boolean := Any_Ready (Level);
               function Walked (X, Y, Over : Integer) return Boolean is
                 (for some J in 1 .. N_Members =>
                    J /= Who and then not Band (J).Is_Dead and then B (Band (J).Pos.X) = X and then B (Band (J).Pos.Y) = Y
                    and then B (Band (J).Pos.Z + 0.01) < Over + Castle.Nav.Head_B
                    and then abs (Band (J).Pos.X - Band (J).Prev.X) + abs (Band (J).Pos.Y - Band (J).Prev.Y) >= 0.001);
               N : Natural := 0;
            begin
               Sim_Level := Level;
               while N < Pile_Bout_B loop
                  declare
                     Bi, Bj : Integer := -1;
                     Best_D : Float := Float'Last;
                  begin
                     for I in 0 .. W - 1 loop
                        for J in 0 .. H - 1 loop
                           if Whose (I, J) in Its_Ground | Island and then not Chosen (I, J) then
                              declare
                                 D : constant Float := Flat_Dist ((Mid (Gx0 + I), Mid (Gy0 + J), 0.0), Wm.Pos);
                              begin
                                 if D <= Reach and then D < Best_D and then Make_At (I, J, Level)
                                   and then (not Any or else Ready (I, J, Level))
                                   and then not Waiting_For_Clearance ((Mid (Gx0 + I), Mid (Gy0 + J), 0.0), 0.2)
                                   and then not Walked (Gx0 + I, Gy0 + J, Integer'Max (Top_Of (I, J), Level) + 1)
                                 then
                                    Best_D := D;
                                    Bi := I;
                                    Bj := J;
                                 end if;
                              end;
                           end if;
                        end loop;
                     end loop;
                     exit when Bi < 0;
                     Chosen (Bi, Bj) := True;
                     N := N + 1;
                  end;
               end loop;
               Moves := N > 0;
            end;
         elsif Plan_Only then
            Moves := False;            --  (nothing of it is moved here: it is the band's to make)
         elsif not Again then
            Moves := To_Do_At (Level, Lifted => True);
         end if;
         if not Moves then
            for I in 0 .. W - 1 loop
               for J in 0 .. H - 1 loop
                  if Whose (I, J) = Its_Ground
                    and then Flat_Kind (Gx0 + I, Gy0 + J, Was (I, J), Level) in Flat_Never | Flat_Waits
                    and then not (By_Band and then Make_At (I, J, Level))
                  then
                     Note.Left := Note.Left + 1;
                  end if;
               end loop;
            end loop;
         end if;
         --  (the band's to make: what there is of it, for its note)
         if Plan_Only then
            for I in 0 .. W - 1 loop
               for J in 0 .. H - 1 loop
                  if Make_At (I, J, Level) then
                     declare
                        T : constant Integer := Top_Of (I, J);
                     begin
                        Note.To_Make := Note.To_Make + 1;
                        Note.To_Move := Note.To_Move + abs (T - Level);
                        Note.Cut_Most := Natural'Max (Note.Cut_Most, Integer'Max (0, T - Level));
                        Note.Fill_Most := Natural'Max (Note.Fill_Most, Integer'Max (0, Level - T));
                     end;
                  end if;
               end loop;
            end loop;
            Note.By_Band := Note.To_Make > 0;
         end if;
         if Moves then
            --  (its bushes are to be known first: a stack is looked through for them some ticks after
            --  the stake is put, and a stockpile put down with the stake came before that: a bush not
            --  yet known stood where it was while the floor was filled in round it, in a pit)
            if Version_Src /= null then
               for SX in Integer (Float'Floor (Float (Gx0 - 8) * 0.25 / 8.0)) .. Integer (Float'Floor (Float (Gx0 + W + 8) * 0.25 / 8.0)) loop
                  for SY in Integer (Float'Floor (Float (Gy0 - 8) * 0.25 / 8.0)) .. Integer (Float'Floor (Float (Gy0 + H + 8) * 0.25 / 8.0)) loop
                     if SX in Indexed_Grid'Range (1) and then SY in Indexed_Grid'Range (2)
                       and then (not Indexed (SX, SY) or else Indexed_Far (SX, SY)) and then Own_V (SX, SY) > 0
                     then
                        Index_Stack (SX, SY);
                     end if;
                  end loop;
               end loop;
            end if;
            --  the bushes that stand on it or on an island of it, lifted off
            for K in 1 .. N_Bushes loop
               if Bushes (K).N > 0
                 and then (for some I in 1 .. Bushes (K).N =>
                             In_Grid (Integer (Bushes (K).Blocks (I).X), Integer (Bushes (K).Blocks (I).Y))
                             and then Whose (Integer (Bushes (K).Blocks (I).X) - Gx0,
                                             Integer (Bushes (K).Blocks (I).Y) - Gy0) in Its_Ground | Island
                             --  (a bout: those alone that have a block over a column of it)
                             and then (Mode /= Flat_Bout
                                       or else Chosen (Integer (Bushes (K).Blocks (I).X) - Gx0,
                                                       Integer (Bushes (K).Blocks (I).Y) - Gy0)))
                 and then N_Lift + Bushes (K).N <= Max_Lifted
               then
                  for I in 1 .. Bushes (K).N loop
                     declare
                        P : Block_Pos renames Bushes (K).Blocks (I);
                     begin
                        N_Lift := N_Lift + 1;
                        Lift (N_Lift) := (K, I, P, Read_Src (Integer (P.X), Integer (P.Y), Integer (P.Z)));
                        Bush_Of.Exclude (Key_Of (Integer (P.X), Integer (P.Y), Integer (P.Z)));
                        Write_One (Integer (P.X), Integer (P.Y), Integer (P.Z), Air_Block);
                     end;
                  end loop;
                  Note.Bushes := Note.Bushes + 1;
               end if;
            end loop;
            --  the islands' ground as it lies (read with the bushes off it)
            for I in 0 .. W - 1 loop
               for J in 0 .. H - 1 loop
                  if Whose (I, J) = Island then
                     Was (I, J) := Top_From_Above (Gx0 + I, Gy0 + J);
                     Now (I, J) := Was (I, J);
                  end if;
               end loop;
            end loop;
            --  its ground, and its islands', brought to the level (a bout: the columns chosen for it)
            for I in 0 .. W - 1 loop
               for J in 0 .. H - 1 loop
                  if Whose (I, J) in Its_Ground | Island and then (Mode /= Flat_Bout or else Chosen (I, J)) then
                     declare
                        X : constant Integer := Gx0 + I;
                        Y : constant Integer := Gy0 + J;
                        T : constant Integer := Was (I, J);
                     begin
                        if T /= Level and then Flat_To_Make (X, Y, T, Level) then
                           Lift_Unlisted (X, Y, T);
                        end if;
                        case Flat_Kind (X, Y, T, Level) is
                           when At_Level =>
                              --  (a boulder whose top lies at the level: no block of it in the floor's
                              --  top either.  Left there, the band prised it out from the stockpile's
                              --  edge inwards: eight block columns of a floor stood three blocks low
                              --  on its twelfth day, at the square at 1172 1092)
                              if Mat (X, Y, T) /= Flat_Top (Mat (X, Y, T)) then
                                 Write_Src (X, Y, T, (Mat => Flat_Top (Mat (X, Y, T)), State => 0));
                                 if Mode = Flat_Bout then
                                    Flat_Res.Cols := Flat_Res.Cols + 1;
                                 end if;
                              end if;
                           when Flat_Never | Flat_Waits =>
                              if Whose (I, J) = Its_Ground then
                                 Note.Left := Note.Left + 1;
                              end if;
                           when To_Move =>
                              declare
                                 Top_Was : constant Material := Flat_Top (Mat (X, Y, T));
                              begin
                                 Cut_Plants (X, Y, T);
                                 for Row in reverse Level + 1 .. T loop
                                    Write_Src (X, Y, Row, Air_Block);
                                 end loop;
                                 for Row in T .. Level - 1 loop
                                    Write_Src (X, Y, Row, (Mat => Dirt, State => 0));
                                 end loop;
                                 Write_Src (X, Y, Level, (Mat => Top_Was, State => 0));
                                 --  (where the floor comes up under a tree's leaves they are lopped as
                                 --  high as a serf stands: else the place under them is no place to walk)
                                 if Level > T then
                                    for Row in Level + 1 .. Level + Castle.Nav.Head_B loop
                                       if Mat (X, Y, Row) in Crown then
                                          Write_Src (X, Y, Row, Air_Block);
                                       end if;
                                    end loop;
                                 end if;
                                 Now (I, J) := Level;
                                 Note.Cut_Most := Natural'Max (Note.Cut_Most, Integer'Max (0, T - Level));
                                 Note.Fill_Most := Natural'Max (Note.Fill_Most, Integer'Max (0, Level - T));
                                 Note.Moved := Note.Moved + abs (T - Level);
                                 if Mode = Flat_Bout then
                                    Flat_Res.Cols := Flat_Res.Cols + 1;
                                    Flat_Res.Blocks := Flat_Res.Blocks + abs (T - Level);
                                 else
                                    Ground_Once_N := Ground_Once_N + abs (T - Level);      --  (by nobody)
                                 end if;
                              end;
                        end case;
                     end;
                  end if;
               end loop;
            end loop;
            --  (a bout: a column chosen for it that was not made level after all is none of its columns)
            if Mode = Flat_Bout then
               for I in 0 .. W - 1 loop
                  for J in 0 .. H - 1 loop
                     if Chosen (I, J) and then Now (I, J) /= Level then
                        Chosen (I, J) := False;
                     end if;
                  end loop;
               end loop;
            end if;
            --  the bushes put back, each block as far up or down as the ground of its own column went
            for L in 1 .. N_Lift loop
               declare
                  K  : constant Natural := Lift (L).Bush;
                  P  : Block_Pos renames Lift (L).P;
                  X  : constant Integer := Integer (P.X);
                  Y  : constant Integer := Integer (P.Y);
                  Dz : constant Integer :=
                    (if In_Grid (X, Y) and then Whose (X - Gx0, Y - Gy0) in Its_Ground | Island
                     then Now (X - Gx0, Y - Gy0) - Was (X - Gx0, Y - Gy0) else 0);
               begin
                  P.Z := Integer_16 (Integer (P.Z) + Dz);
                  if K > 0 then
                     Bushes (K).Blocks (Lift (L).Index) := P;
                  end if;
                  if Mat (X, Y, Integer (P.Z)) in Air | Tall_Grass | Wild_Grain | Wild_Vegetables then
                     Write_One (X, Y, Integer (P.Z), Lift (L).Bl);
                     if K > 0 then
                        Bush_Of.Include (Key_Of (X, Y, Integer (P.Z)), K);
                     end if;
                  end if;
               end;
            end loop;
            for K in 1 .. N_Bushes loop
               if Bushes (K).N > 0 and then (for some L in 1 .. N_Lift => Lift (L).Bush = K) then
                  declare
                     X : constant Integer := B (Bushes (K).Centre.X);
                     Y : constant Integer := B (Bushes (K).Centre.Y);
                  begin
                     if In_Grid (X, Y) and then Whose (X - Gx0, Y - Gy0) in Its_Ground | Island
                       and then Now (X - Gx0, Y - Gy0) >= 0
                     then
                        Bushes (K).Centre.Z := Float (Now (X - Gx0, Y - Gy0) + 1) * 0.25;
                     end if;
                  end;
               end if;
            end loop;
         end if;
         --  its places at that height; one with a column in it that is never moved (rock, water)
         --  is a place no more: nothing is put half on a boulder (Cell_In_Rock keeps it closed)
         for C in 1 .. N_Cells loop
            declare
               Cl : Cell renames Cells (C);
               Cs : constant Float := Cos (Cl.Turn);
               Sn : constant Float := Sin (Cl.Turn);
               Own : Boolean := False;       --  a column of it is never moved
               Done : Boolean := True;       --  all of its square metre is at the level
            begin
               if Cl.Zone = Z and then not Cl.Overflow and then Cl.Fit = Ground then
                  for Bx in B (Cl.Centre.X - 0.75) .. B (Cl.Centre.X + 0.75) loop
                     for By in B (Cl.Centre.Y - 0.75) .. B (Cl.Centre.Y + 0.75) loop
                        declare
                           Dx : constant Float := (Float (Bx) + 0.5) * 0.25 - Cl.Centre.X;
                           Dy : constant Float := (Float (By) + 0.5) * 0.25 - Cl.Centre.Y;
                        begin
                           if abs (Dx * Cs + Dy * Sn) < 0.5 and then abs (Dy * Cs - Dx * Sn) < 0.5
                             and then In_Grid (Bx, By) and then Whose (Bx - Gx0, By - Gy0) = Its_Ground
                           then
                              --  (the band's to make: a column still to make is no column left for good, nor one
                              --  at the level, whatever it reads with a bush over it or a boulder's block on top)
                              if By_Band and then Make_At (Bx - Gx0, By - Gy0, Level) then
                                 Done := False;
                              else
                                 case Flat_Kind (Bx, By, Now (Bx - Gx0, By - Gy0), Level) is
                                    when At_Level => null;
                                    when Flat_Never => Own := True;
                                    when Flat_Waits | To_Move => Done := False;
                                 end case;
                              end if;
                           end if;
                        end;
                     end loop;
                  end loop;
                  Cl.Centre.Z := Float (Level + 1) * 0.25;
                  Cl.Level_Ok := Done;
                  if Own and then not Cl.Closed then
                     Cl.Closed := True;
                     Note.Shut := Note.Shut + 1;
                  elsif By_Band and then not Own and then not Done and then not Cl.Closed then
                     --  (the band's to make: closed until its own square metre is at the level)
                     Cl.Closed := True;
                     Zones_Ver := Zones_Ver + 1;
                  elsif By_Band and then not Own and then Done and then Cl.Closed
                    and then not (Zn.Leaving or else (Box_Fell_On and then Cell_Has_Trunk (C)) or else Cell_In_Rock (C)
                                  or else Stores_Moved or else Cell_Spoken_For (C))
                  then
                     --  (and opened once it is, unless something else keeps it closed: as Remove_Stockpile reads it)
                     Cl.Closed := False;
                     Zones_Ver := Zones_Ver + 1;
                  end if;
               end if;
            end;
         end loop;
         if Moves and then Mode = Flat_Bout then
            Read_Zone_Ground (Z);
            --  (a bout: whoever stands still in a column of it stands on its ground now, let down or lifted, the
            --  one at the bout with them; what lies on one lies on it.  Nobody's way is found again, as at the
            --  stable's levelling: a column someone was walking over was left for the next bout)
            declare
               function Of_Bout (P : Vec3) return Boolean is
                 (In_Grid (B (P.X), B (P.Y)) and then Chosen (B (P.X) - Gx0, B (P.Y) - Gy0));
               Floor_M : constant Float := Float (Level + 1) * 0.25;
            begin
               for M of Band (1 .. N_Members) loop
                  if not M.Is_Dead and then Of_Bout (M.Pos)
                    and then abs (M.Pos.X - M.Prev.X) + abs (M.Pos.Y - M.Prev.Y) < 0.001
                    and then abs (M.Pos.Z - Floor_M) <= Float (Flat_Most_B) * 0.25 + 0.01
                    and then (for all Up in 1 .. Castle.Nav.Head_B =>
                                Class_Of (Mat (B (M.Pos.X), B (M.Pos.Y), Level + Up)) /= Solid)
                  then
                     M.Pos.Z := Floor_M;
                     M.Prev := M.Pos;
                  end if;
               end loop;
               for P in 1 .. N_Piles loop
                  if Piles (P).Count > 0 and then Of_Bout (Piles (P).Centre) then
                     Piles (P).Centre.Z := Floor_M;
                  end if;
               end loop;
               for K in 1 .. N_Carcasses loop
                  if Carcasses (K).Used and then Carcasses (K).Lying and then Of_Bout (Carcasses (K).Centre) then
                     Carcasses (K).Centre.Z := Floor_M;
                  end if;
               end loop;
            end;
         elsif Moves then
            Read_Zone_Ground (Z);
            Settle_On (Z);
            --  (and whoever stands on an island of it that was moved)
            for M of Band (1 .. N_Members) loop
               if not M.Is_Dead and then In_Grid (B (M.Pos.X), B (M.Pos.Y))
                 and then Whose (B (M.Pos.X) - Gx0, B (M.Pos.Y) - Gy0) = Island
                 and then Now (B (M.Pos.X) - Gx0, B (M.Pos.Y) - Gy0) /= Was (B (M.Pos.X) - Gx0, B (M.Pos.Y) - Gy0)
               then
                  M.Pos.Z := Float (Now (B (M.Pos.X) - Gx0, B (M.Pos.Y) - Gy0) + 1) * 0.25;
                  M.Prev.Z := M.Pos.Z;
               end if;
            end loop;
         end if;
         --  (the band's to make: what is left of it, and whether it is made: nothing of its ground left to make)
         if By_Band then
            Flat_Res.Left := Left_At (Level);
            if Zn.Built /= (Flat_Res.Left = 0) then
               Zn.Built := Flat_Res.Left = 0;
               Zones_Ver := Zones_Ver + 1;
               if Zn.Built then
                  Ground_Made_N := Ground_Made_N + 1;
               end if;
            end if;
         end if;
         if Mode = Flat_Put and then not Again then
            Flat_N := Flat_N + 1;
            Flat_Last := Note;
            Rim_Floor_Ver := Natural'Last;       --  (its places have their height now: Rim_Floor_Of reads it again)
         end if;
         Free_All;
      end;
   end Flatten_Pile;
end Pile_Ground;
