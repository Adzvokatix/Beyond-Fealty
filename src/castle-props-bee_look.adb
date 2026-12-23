--  The skep is assembled from this one bound length of straw. Use a
--  single wood skin for the scaffold of the bench and its landing ledges.
separate (Castle.Props)
function Bee_Look (Part : Bee_Part) return Castle.Figures.Look_Id is
   use Castle.Colors;

   function Paint (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (Wf, Hf);
      Grain : constant Float := 0.90 + H * 0.19;
   begin
      case Part is
         when Straw_Coil =>
            if F = Neg_X then
               return Hex (Warm_Umber, Grain * 0.84);
            elsif F = Pos_X and then U = 2 then
               return Hex (Sand_Tan, Grain * 0.95);
            elsif F = Pos_X and then U = 3 then
               return Hex (Brightened_Gold, Grain * 1.08);
            end if;
            return Hex ((if F = Pos_Z or else V = 1 then Brightened_Gold else Gilded_Amber), Grain);
         when Hive_Wood =>
            return Hex ((if F in Pos_Y | Neg_Y then Dark_Bark else Weathered_Oak),
                        Grain * (if U mod 3 = 0 then 1.13 else 1.44));
         when Water_Dish =>
            return (case Box is
                       when 1 => Hex (Warm_Umber, Grain),
                       when 2 => Hex (Cool_Stone_Blue, Grain * 2.15),
                       when others => Hex (Sand_Tan, Grain * 1.3));
         when Honey_Crock | Open_Crock =>
            return (case Box is
                       when 1 | 3 => (if Part = Open_Crock and then F = Pos_Z and then Box = 3
                                      then Hex (Brightened_Gold, Grain) else Hex (Warm_Umber, Grain)),
                       when 2 => Hex ((if V = 1 then Gilded_Amber else Warm_Umber), Grain * 1.39),
                       when 4 => Hex (Sand_Tan, Grain * 1.89),     --  cloth over the mouth
                       when others => Hex (Dark_Bark, Grain));
         when Bound_Wax =>
            return (if Box > 3 then Hex (Warm_Umber, Grain)
                    elsif F = Pos_Z then RGBA (235, 205, 125)
                    else Hex (Brightened_Gold, Grain * (if Box = 2 then 1.11 else 1.0)));
         when Flying_Bee =>
            return (if Box = 1 then Hex (Brightened_Gold)
                    elsif Box = 2 then Hex (Dark_Bark, 0.5)
                    else RGBA (208, 212, 190));
         when Swarm_Cluster =>
            return (if Box > 3 then Hex ((if F = Pos_Z then Aspen_Green else Forest_Gold_Green), Grain)
                    elsif H < 0.14 then Hex (Gilded_Amber) elsif H < 0.53 then Hex (Dark_Bark, 0.57)
                    else Hex (Warm_Umber, 0.82));
      end case;
   end Paint;

   function Make (Specs : Box_Specs) return Castle.Figures.Look_Id is
     (Many_Boxes (Specs (1 .. (if Part = Open_Crock then 3 else Specs'Last)), Paint'Access,
                  Casts => Part /= Flying_Bee));
begin
   if Bee_Made (Part) then
      return Bee_Looks (Part);
   end if;
   Bee_Looks (Part) :=
     (case Part is
         when Straw_Coil =>
           Make ([((-4.0, -4.0, 0.0), (4.0, 8.0, 3.0), Round => 0.56, others => <>)]),
         when Hive_Wood =>
           Make ([((-2.0, -10.0, -1.0), (4.0, 20.0, 2.0), Round => 0.14, others => <>)]),
         when Water_Dish =>
           Make ([((-2.4, -2.4, 0.0), (4.8, 4.8, 1.35), Round => 0.62, Taper => -0.1, others => <>),
                  ((-2.0, -2.0, 1.22), (4.0, 4.0, 0.19), Round => 0.09, others => <>),
                  ((-1.5, -1.0, 1.3), (1.1, 1.1, 0.48), Round => 0.23, others => <>),
                  ((0.3, 0.2, 1.3), (0.84, 0.84, 0.71), Round => 0.32, others => <>)]),
         when Honey_Crock | Open_Crock =>
           Make ([((-1.55, -1.55, 0.0), (3.1, 3.1, 0.66), Round => 0.24, others => <>),
                  ((-1.84, -1.84, 0.29), (3.68, 3.68, 3.0), Round => 0.89, others => <>),
                  ((-1.26, -1.26, 2.96), (2.52, 2.52, 0.88), Round => 0.29, others => <>),
                  ((-1.52, -1.52, 3.42), (3.04, 3.04, 0.88), Round => 0.4, others => <>),
                  ((-1.57, -1.57, 3.62), (3.14, 3.14, 0.20), Round => 0.1, others => <>)]),
         when Bound_Wax =>
           Make ([((-2.14, -2.05, 0.0), (4.28, 4.10, 0.75), Round => 0.29, others => <>),
                  ((-2.10, -2.1, 0.75), (4.20, 4.20, 0.72), Round => 0.29, others => <>),
                  ((-2.09, -2.05, 1.47), (4.18, 4.10, 0.76), Round => 0.29, others => <>),
                  ((-0.19, -2.16, 0.0), (0.38, 4.32, 2.32), Round => 0.1, others => <>),
                  ((-2.22, -0.16, 0.0), (4.44, 0.32, 2.34), Round => 0.1, others => <>)]),
         when Flying_Bee =>
           Make ([((-0.33, -0.17, -0.17), (0.66, 0.34, 0.34), others => <>),
                  ((0.01, -0.18, -0.18), (0.23, 0.36, 0.36), others => <>),
                  ((-0.15, -0.43, 0.14), (0.22, 0.86, 0.09), others => <>)]),
         when Swarm_Cluster =>
           Make ([((-1.91, -1.66, -1.31), (3.82, 3.32, 2.36), Round => 0.8, others => <>),
                  ((-1.36, -1.39, -2.80), (2.72, 2.78, 1.92), Round => 0.66, others => <>),
                  ((-0.61, -0.87, -3.63), (1.46, 1.39, 1.24), Round => 0.53, others => <>),
                  --  Leaf tips at the ends of the fork in Put_Swarm.
                  ((2.35, -2.28, 1.78), (1.94, 0.88, 0.40), Round => 0.19, others => <>),
                  ((2.03, -3.26, 1.91), (0.79, 1.51, 0.32), Round => 0.15, others => <>),
                  ((-4.33, 1.28, 3.76), (1.84, 1.08, 0.43), Round => 0.21, others => <>),
                  ((-3.08, 0.04, 3.96), (0.87, 1.98, 0.33), Round => 0.16, others => <>)]));
   Bee_Made (Part) := True;
   return Bee_Looks (Part);
end Bee_Look;
