--  Check the paid blueprint, including the joints that cannot be seen once
--  the roof is on.  Coordinates below are in the frame of the house.
with Ada.Text_IO; use Ada.Text_IO;
with Castle.Blocks; use Castle.Blocks;
with Castle.Buildings; use Castle.Buildings;
with Castle.Hash;

procedure Bay_Check is
   H : House;
   type Grid is array (-1 .. 39, -1 .. 24, 0 .. 23) of Material;
   Cells, Original : Grid;
   --  A floor turns round the door and can reach beyond the unturned frame.
   type Floor_Grid is array (-24 .. 62, -40 .. 40) of Boolean;
   type Finish_Grid is array (-1 .. 39, -1 .. 24, 0 .. 23) of Natural;
   Boards, First_Floor : Floor_Grid;
   Joinery, Finish, First_Finish : Finish_Grid;
   Floors, Pieces, Dressed_Planks : Natural;
   Seen : array (Bay_End) of Boolean := [others => False];

   procedure Require (Pass : Boolean; Why : String) is
   begin
      if not Pass then
         raise Program_Error with Why;
      end if;
   end Require;

   procedure Place (Bx, By, Bz : Integer; M : Material; S : Stage; State : Natural) is
      U : constant Integer := (Bx - H.Fx) * H.Ux + (By - H.Fy) * H.Uy;
      V : constant Integer := (Bx - H.Fx) * H.Vx + (By - H.Fy) * H.Vy;
      Z : constant Integer := Bz - H.Pad;
      A, B : Float;
      Door : Opening renames H.Openings (1);
   begin
      if S = Floor then
         Require (not Boards (U, V), "floor paid twice");
         Boards (U, V) := True;
         Floors := Floors + 1;
         Back_Turn (H, Float (U), Float (V), A, B);
         Require (Z = -1 and then (Inside_Frame (H, A, B)
                  or else (B in -0.5 .. 0.0 and then A in Float (Door.Offset) - 0.5 ..
                    Float (Door.Offset + Door.Width) - 0.5)), "floor outside frame" & U'Image & V'Image
                      & Z'Image & H.Bay'Image & H.W'Image & H.D'Image & Door.Offset'Image);
      elsif S = Dress then
         Require (State >= Dressed and then Cells (U, V, Z) = M, "dressing changed material");
         Finish (U, V, Z) := State;
         if M = Plank then
            Dressed_Planks := Dressed_Planks + 1;
         end if;
      elsif S in Trim .. Roof and then M /= Air then
         if Cells (U, V, Z) /= Air then
            raise Program_Error with "paid twice at" & U'Image & V'Image & Z'Image;
         end if;
         Cells (U, V, Z) := M;
         Joinery (U, V, Z) := State;
         if State = Piece then
            Require (Bay_Step (H, U, V) > 0 and then Z < H.Wall_H, "piece outside return");
            Pieces := Pieces + 1;
         end if;
      end if;
   end Place;
   procedure Draw is new Blueprint (Place);

   procedure Check is
      Door : Opening renames H.Openings (1);
   begin
      Cells := [others => [others => [others => Air]]];
      Boards := [others => [others => False]];
      Finish := [others => [others => [others => 0]]];
      Joinery := Finish;
      Floors := 0;
      Pieces := 0;
      Dressed_Planks := 0;
      Draw (H);
      Require (Floors >= 800 and then (H.Turn /= 0 or else Floors = 802 + Door.Width), "floor area");
      Require (Pieces = 2 * (2 * Bay_B - 1) * H.Wall_H, "missing angled course");
      Require (Dressed_Planks > 0, "gable not fitted to thatch");
      --  At each end the upright king receives two rafters. At their
      --  feet the bottom log seats squarely on the plate. The board
      --  above each rafter keeps its lower cut when the roof is dressed.
      for High in Boolean loop
         for V in 3 .. H.D - 4 loop
            if V not in H.D / 2 - 1 .. H.D / 2 then
               declare
                  U : constant Integer := Gable_U (H, High, V);
                  Z : constant Integer := H.Wall_H + Integer'Min (V, H.D - 1 - V) - 3;
                  Cut : constant Natural := Rafter_Cut + (if H.Vx = 0 then 2 else 0)
                    + Boolean'Pos ((V < H.D / 2) = (H.Vx + H.Vy > 0));
               begin
                  Require (Cells (U, V, Z) = Log and then Joinery (U, V, Z) = Cut, "upper rafter");
                  Require (Cells (U, V, Z + 1) = Plank and then Joinery (U, V, Z + 1) = Cut
                           and then Finish (U, V, Z + 1) = Dressed + Cut, "plank above the rafter");
                  if Z = H.Wall_H + 1 then
                     Require (Cells (U, V, Z - 1) = Log and then Joinery (U, V, Z - 1) = 0, "rafter foot");
                  elsif Z > H.Wall_H + 1 then
                     Require (Cells (U, V, Z - 1) = Log and then Joinery (U, V, Z - 1) = Under + Cut
                              and then Cells (U, V, Z - 2) = Plank and then Joinery (U, V, Z - 2) = Under + Cut,
                              "plank below the rafter");
                  end if;
               end;
            end if;
         end loop;
      end loop;
      --  Follow the outer sheaf on either face of the roof. Only the
      --  courses that meet a wider one uphill need an extended edge.
      for V in -1 .. H.D loop
         for High in Boolean loop
            declare
               D : constant Integer := Integer'Min (V + 1, H.D - V);
               Z : constant Integer := H.Wall_H - 1 + D;
               function Edge_At (Row : Integer) return Integer is
                  U : Integer := (if High then H.W else -1);
               begin
                  while Cells (U, Row, H.Wall_H - 1 + Integer'Min (Row + 1, H.D - Row)) /= Thatch loop
                     U := U + (if High then -1 else 1);
                  end loop;
                  return U;
               end Edge_At;
               U : constant Integer := Edge_At (V);
               Next : constant Integer := Edge_At (V + (if V < H.D / 2 then 1 else -1));
               Wider : constant Boolean := Next /= U;
            begin
               Require (abs (Next - U) <= 1 and then (Finish (U, V, Z) / At_Eave mod 4 = 3) = Wider,
                        "verge misses the next course");
               if D > 0 then
                  Require (Finish (U, V, Z - 1) = Finish (U, V, Z) + Under, "underside misses verge");
               end if;
            end;
         end loop;
      end loop;
      for U in Door.Offset .. Door.Offset + Door.Width - 1 loop
         for Z in 0 .. Door.Height - 1 loop
            Require (Cells (U, 0, Z) = Air, "doorway blocked");
         end loop;
      end loop;
      for V in 0 .. H.D - 1 loop
         for U in 0 .. H.W - 1 loop
            declare
               Lo : constant Integer := Gable_U (H, False, V);
               Hi : constant Integer := Gable_U (H, True, V);
               Step : constant Natural := Bay_Step (H, U, V);
               Post : constant Boolean := U = Gable_U (H, H.Bay = Right_Bay, V)
                 and then Integer'Min (V, H.D - 1 - V) in 0 | Bay_B;
               Wall : constant Boolean := U = Lo or else U = Hi or else Step > 0
                 or else (V in 0 | H.D - 1 and then U in Lo .. Hi
                          and then (V /= 0 or else U not in Door.Offset .. Door.Offset + Door.Width - 1));
            begin
               Require ((Cells (U, V, 0) /= Air) = Wall, "open wall or stray corner");
               if Post or else Step > 0 then
                  for Z in 0 .. H.Wall_H - 1 loop
                     Require (Cells (U, V, Z) = (if Post or else Z = H.Wall_H - 1 then Log else Plank),
                              "broken post or return");
                  end loop;
               end if;
               if U = Lo or else U = Hi or else Step > 0 then
                  for Z in H.Wall_H - 1 .. H.Wall_H - 1 + Integer'Min (V + 1, H.D - V) loop
                     Require (Cells (U, V, Z) /= Air, "gap below thatch");
                  end loop;
               end if;
            end;
         end loop;
      end loop;
   end Check;

   --  Hold the doorway on its path, exchanging left and right in the same
   --  plan. Choosing another seed would also change the openings and frame.
   procedure Mirror is
   begin
      H.Turn := -H.Turn;
      H.Bay := (if H.Bay = Left_Bay then Right_Bay else Left_Bay);
      for K in 1 .. H.Open_N loop
         declare
            O : Opening renames H.Openings (K);
         begin
            case O.Side is
               when Front | Back => O.Offset := H.W - O.Offset - O.Width;
               when Left => O.Side := Right;
               when Right => O.Side := Left;
            end case;
         end;
      end loop;
   end Mirror;

   procedure Check_Mirror is
      function Reflected (State : Natural) return Natural is
        (case State / Verge_Lo mod 4 is
            when 1 => State - Verge_Lo + Verge_Hi,
            when 2 => State - Verge_Hi + Verge_Lo,
            when others => State);
   begin
      First_Floor := Boards;
      First_Finish := Finish;
      Mirror;
      Check;
      for U in Boards'Range (1) loop
         for V in Boards'Range (2) loop
            Require (Boards (U, V) = First_Floor (H.W - 1 - U, V), "floor or threshold moved on reflection");
         end loop;
      end loop;
      for U in Cells'Range (1) loop
         for V in Cells'Range (2) loop
            for Z in Cells'Range (3) loop
               Require (Cells (U, V, Z) = Original (H.W - 1 - U, V, Z), "mirrored frame or bill changed");
               Require (Finish (U, V, Z) = Reflected (First_Finish (H.W - 1 - U, V, Z)), "roof verge changed");
            end loop;
         end loop;
      end loop;
      Mirror;
   end Check_Mirror;

   procedure Check_Shed (Count : Positive) is
      use Castle.Hash;
      use type U64;
      --  Every emission of the original plan, including stage, state
      --  and order. Existing sheds must keep their paid footprint.
      Earlier : constant array (2 .. 5) of U64 :=
        [9_343_924_664_902_900_461, 818_822_447_959_685_722,
         14_728_271_820_105_575_420, 13_030_961_429_358_158_492];
      Shed : House := Stalls_Design (Count);
      Top : constant Integer := Shed.Wall_H;
      Right_U : constant Integer := Shed.W - 1;
      type Plan is array (-1 .. Shed.W, -1 .. Shed.D, 0 .. Top + Shed.W / 2) of Material;
      Built : Plan;
      Signature, Roof_Print, Reference : U64 := 0;
      procedure Block_At (Bx, By, Bz : Integer; M : Material; S : Stage; State : Natural) is
         U : constant Integer := Bx * Shed.Ux + By * Shed.Uy;
         V : constant Integer := Bx * Shed.Vx + By * Shed.Vy;
      begin
         Signature := Hash_3 (Hash_3 (Signature, Bx, By, Bz), Material'Pos (M), Stage'Pos (S), State);
         if M = Thatch then
            Roof_Print := Hash_3 (Hash_3 (Roof_Print, Bx, By, Bz), Material'Pos (M), Stage'Pos (S), State);
         end if;
         if S = Floor then
            return;
         elsif S = Dress then
            Require (Built (U, V, Bz) = M and then State >= Dressed, "shed dressing changed material");
         elsif Shed.Boarded_Stalls then
            Require (M /= Daub and then Built (U, V, Bz) = Air, "boarded shed overwrote a joint");
            if S = Trim and then M = Log and then Bz >= Top and then V in 1 .. Shed.D - 2
              and then U in 2 .. 4 | 7 .. 9
            then
               Require (V mod Stall_B = 0 and then
                 (if Bz = Top + Integer'Min (U, Right_U - U) - 2 then State = 0
                  else State in Under + Rafter_Cut .. Under + Rafter_Cut + 3), "fit rafter under the thatch");
            elsif S = Walls and then M = Plank then
               Require (State = (if Bz = Shed.Pad then 0
                                 elsif (if U in 0 | Right_U then Shed.Ux else Shed.Vx) /= 0
                                 then Panel_X else Panel_Y), "board recess or full-width stall sill");
            end if;
         end if;
         Built (U, V, Bz) := M;
      end Block_At;
      procedure Raise_Shed is new Blueprint (Block_At);
      procedure Inspect is
      begin
         --  Entry door, gate to the pen and each horse's open side.
         for O of Shed.Openings (1 .. Shed.Open_N) loop
            for A in O.Offset .. O.Offset + O.Width - 1 loop
               for Z in 0 .. O.Height - 1 loop
                  Require ((if O.Side = Front then Built (A, 0, Z) else Built (Right_U, A, Z)) = Air,
                           "blocked stall or passage");
               end loop;
            end loop;
         end loop;
         for V in 0 .. Shed.D - 1 loop
            for Z in 0 .. Top - 1 loop
               Require (Built (0, V, Z) in Log | Plank, "open weather wall");
            end loop;
         end loop;
         for K in 1 .. Count loop
            declare
               V : constant Integer := K * Stall_B;
            begin
               for U in 0 .. Right_U loop
                  Require (Built (U, V, Top - 1) = Log, "missing tie or plate");
                  for Z in 0 .. Top - 2 loop
                     Require (Built (U, V, Z) =
                       (if U in 0 | 4 | 7 | Right_U then Log
                        elsif K = 1 or else Z < 5 then Plank
                        elsif Z = 5 then Log else Air), "stall post, feed partition or divider");
                  end loop;
                  if U in 5 .. 6 then
                     for Z in Top .. Top + 3 loop
                        Require (Built (U, V, Z) = Log, "king post does not meet the ridge");
                     end loop;
                  elsif U in 2 .. Right_U - 2 then
                     declare
                        Upper : constant Integer := Top + Integer'Min (U, Right_U - U) - 2;
                     begin
                        Require (Built (U, V, Upper) = Log and then Built (U, V, Upper - 1) = Log,
                                 "rafter must sit on the tie and overlap the next section");
                     end;
                  end if;
               end loop;
            end;
         end loop;
      end Inspect;
   begin
      Require (not Shed.Boarded_Stalls and then Shed.W = 12 and then Shed.D = (Count + 1) * 12,
               "shed version or footprint changed");
      Shed.Truss := True;
      Shed.Sill := True;
      Shed.Jambs := False;
      Shed.Ridge := True;
      Shed.Full := True;
      for Way in 0 .. 3 loop
         Shed.Ux := (if Way < 2 then 1 else 0);
         Shed.Uy := 1 - Shed.Ux;
         Shed.Vx := -Shed.Uy;
         Shed.Vy := Shed.Ux;
         Shed.Turn := Way mod 2;
         Shed.Turn_Ground := Shed.Turn /= 0;
         for Boarded in Boolean loop
            Built := [others => [others => [others => Air]]];
            Shed.Boarded_Stalls := Boarded;
            Signature := 0;
            Roof_Print := 0;
            Raise_Shed (Shed);
            if Boarded then
               Require (Roof_Print = Reference, "changed the dressed roof or eaves");
               Inspect;
            else
               Reference := Roof_Print;
               Require (Way /= 0 or else Signature = Earlier (Count), "old stable plan changed");
            end if;
         end loop;
      end loop;
   end Check_Shed;
begin
   for N in 2 .. Max_Stalls loop
      Check_Shed (N);
   end loop;
   for I in 1 .. 64 loop
      declare
         Seed : constant Castle.Hash.U64 := Castle.Hash.Mix (Castle.Hash.U64 (I));
         Old : constant House := Design (Seed, Lumber_Camp => True);
      begin
         H := Design (Seed, Lumber_Camp => True, With_Bay => True);
         Require (Old.Bay = No_Bay and then H.Bay /= No_Bay and then H.Openings (1) = Old.Openings (1),
                  "original plan or landing changed");
      end;
      Seen (H.Bay) := True;
      H.Fx := 100;
      H.Fy := 200;
      H.Uy := 0;
      H.Vy := 1;
      H.Pad := 42;
      H.Truss := True;
      H.Full := True;
      H.Sill := True;
      H.Ridge := True;
      H.Jambs := False;
      Check;
      Original := Cells;
      H.Ux := 0;
      H.Uy := 1;
      H.Vx := -1;
      H.Vy := 0;
      H.Turn_Ground := True;
      for Turn in -1 .. 1 loop
         H.Turn := Turn;
         H.Fitted := Turn /= 0;
         H.Walk := H.Fitted;
         Check;
         Require (Cells = Original, "turn changed the bill or frame");
         Check_Mirror;
      end loop;
   end loop;
   Require (Seen (Left_Bay) and Seen (Right_Bay), "both ends must be exercised");
   Put_Line ("PASS: 64 timber plans and mirrors, roof verges, original and boarded sheds with 2 to 5 stalls");
end Bay_Check;
