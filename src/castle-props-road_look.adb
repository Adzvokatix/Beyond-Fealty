--  The tool rack taken apart for the road. Each timber keeps the
--  section and colour it has in Put_Tool_Rack. Long rails and boards
--  come in halves, with their sawn ends and empty peg holes showing.
--  The bindings stand proud, carrying the weight on the ground.
separate (Castle.Props)
function Road_Look (Part : Road_Piece) return Castle.Figures.Look_Id is
   use Castle.Colors;

   function Paint (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      Grain : constant Float := 0.90 + 0.20 * H;
      Side : constant Boolean := F in Pos_Y | Neg_Y;
      End_On : constant Boolean := F in Pos_X | Neg_X;
      --  Texels from the -X end and the -Y edge, whichever way the face looks.
      Along : constant Natural := (if F = Neg_Y then U else Wf - 1 - U);
      Across : constant Natural := (if F = Neg_Z then Hf - 1 - V else V);
      Rope : constant Unsigned_32 := Hex (Sand_Tan, (if (U + V) mod 2 = 0 then 0.62 + 0.10 * H else 0.78));
      Hole : constant Unsigned_32 := Hex (Dark_Bark, 0.55);
      Timber : constant Unsigned_32 := Hex ((if End_On then Sand_Tan else Weathered_Oak), Grain);
   begin
      case Part is
         when Post_Row =>
            if Box > 4 then
               return Rope;
            elsif Box = 1 and then not End_On then
               return Hex (Warm_Umber, Grain);
            elsif (Box = 2 and then F = Pos_Z and then Across = 1 and then Along in 1 | 5 | 8 | 12 | 15 | 19 | 22)
              or else (Box = 3 and then Side and then V = 0 and then Along in 4 | 12 | 20)
            then
               return Hole;
            end if;
            return Timber;
         when Half_Sill =>
            if Box > 1 then
               return Rope;
            elsif F in Pos_Z | Neg_Z and then Along in 1 .. 2 and then Across in 2 .. 3 then
               return Hole;                                  --  the post's foot goes through here
            end if;
            return Timber;
         when Shelf_Parts =>
            --  The pegs lie across the load, so their cut ends face Y.
            return (if Box > 22 then Rope
                    elsif Box > 2 then Hex ((if Side then Sand_Tan else Weathered_Oak), Grain)
                    else Timber);
         when Open_Chest =>
            --  The leather, bands and lid of the shut chest in Make_Packs.
            declare
               Worn : constant Float := (0.86 + 0.18 * H) * (if V mod 3 = 1 then 0.92 else 1.0);
               Band : constant Boolean := (if Box in 3 | 4 then U in 0 | Wf - 1 else U in 1 | Wf - 2);
               Rim : constant Boolean := Box = 7 and then (U in 0 | Wf - 1 or else V in 0 | Hf - 1);
               Inside : constant Boolean := not Rim and then
                 F = (case Box is when 1 => Pos_Y, when 2 | 7 => Neg_Y, when 3 => Pos_X, when 4 => Neg_X,
                                  when others => Neg_Z);
            begin
               return Hex ((case Box is
                               when 1 .. 4 | 7 => (if Inside then Dark_Bark elsif Band then Iron
                                                   elsif Box = 7 then Weathered_Oak else Aged_Leather),
                               when 5 => Daub_Clay,
                               when 6 => (if F = Pos_Y or else (F = Pos_Z and then V = Hf - 1) then Aged_Leather
                                          else Daub_Clay),
                               when others => Iron), Worn);
            end;
      end case;
   end Paint;

   type Places is array (Positive range <>) of Float;
   Hands : constant Places := [-3.8, 3.8];          --  19 cm either side of the middle
   --  Every peg on the standing rack, long ones between the hands.
   Pegs : constant Places := [2.0, 2.0, 2.0, 3.6, 3.1, 3.1, 3.9, 4.9, 5.7, 5.9,
                              5.7, 5.7, 5.2, 3.9, 3.1, 3.1, 3.1, 2.0, 2.0, 2.0];
   Specs : Box_Specs (1 .. Max_Boxes);
   N : Natural := 0;
   procedure Piece (X, Y, Z, Long, Wide, Tall : Float; Round : Float := Auto_Round) is
   begin
      N := N + 1;
      Specs (N) := (Lo => (X, Y, Z), Size => (Long, Wide, Tall), Round => Round, others => <>);
   end Piece;
begin
   if Road_Made (Part) then
      return Road_Looks (Part);
   end if;
   case Part is
      when Post_Row =>
         --  Lay the high rail flat over the post and the lower
         --  rail. Stand the cap on edge. The inner row takes the
         --  rod sections at opposite edges (Put_Packed).
         Piece (-11.0, -1.0, 0.04, 22.0, 2.0, 1.92);
         Piece (-12.5, -1.7, 1.96, 25.0, 2.84, 1.0);
         Piece (-12.0, -2.0, 0.04, 24.0, 1.0, 1.92);
         Piece (-12.5,  1.14, 0.04, 25.0, 0.92, 2.4);
         --  Flat lashings, including a turn at each end to cradle
         --  the rolled line and float beyond the shorter post.
         for X of Places'[-11.7, -9.0, -3.8, 3.8, 9.0, 11.7] loop
            Piece (X - 0.25, -2.1, 0.0, 0.5, 4.2, 0.04, 0.0);
            Piece (X - 0.25, -2.1, 2.96, 0.5, 4.2, 0.04, 0.0);
            Piece (X - 0.25, -2.1, 0.04, 0.5, 0.04, 2.92, 0.0);
            Piece (X - 0.25, 2.06, 0.04, 0.5, 0.04, 2.92, 0.0);
         end loop;
      when Half_Sill =>
         Piece (-12.5, -4.42, 0.08, 25.0, 8.84, 0.84);
         for X of Hands loop
            Piece (X - 0.25, -4.5, 0.0, 0.5, 9.0, 1.0);
         end loop;
      when Shelf_Parts =>
         --  Bucket shelf and bow rest end to end, the pegs beside them.
         Piece (-10.7, -4.17, 0.08, 17.0, 2.3, 0.84);
         Piece (6.35, -4.17, 0.08, 4.4, 2.4, 0.75);
         for J in Pegs'Range loop
            Piece (-7.8 + 0.78 * Float (J - 1), -1.7, 0.1, 0.72, Pegs (J), 0.8);
         end loop;
         Piece (-7.95, -1.1, 0.03, 15.9, 0.4, 0.94);
         Piece (-10.85, -3.4, 0.03, 21.7, 0.4, 0.94);
         for X of Hands loop
            Piece (X - 0.25, -4.25, 0.0, 0.5, 5.75, 1.0);
         end loop;
      when Open_Chest =>
         Piece (-9.5, -5.0, 0.0, 19.0, 0.6, 8.0);
         Piece (-9.5, 4.4, 0.0, 19.0, 0.6, 8.0);
         Piece (-9.5, -4.4, 0.0, 0.6, 8.8, 8.0);
         Piece (8.9, -4.4, 0.0, 0.6, 8.8, 8.0);
         --  Canvas over whatever is left inside, one edge turned back.
         Piece (-8.9, -4.4, 0.3, 17.8, 8.8, 6.1, 0.8);
         Piece (-8.9, -4.4, 6.2, 17.8, 4.9, 0.6);
         --  The lid stands on its hinges at the back, straps behind.
         Piece (-9.7, 5.1, 8.0, 19.4, 3.6, 10.2, 1.4);
         Piece (-7.2, 8.0, 7.9, 1.35, 0.87, 10.4);
         Piece (5.85, 8.0, 7.9, 1.35, 0.87, 10.4);
         Piece (-0.9, -5.36, 5.5, 1.8, 0.57, 2.0);
   end case;
   Road_Looks (Part) := Many_Boxes (Specs (1 .. N), Paint'Access);
   Road_Made (Part) := True;
   return Road_Looks (Part);
end Road_Look;
