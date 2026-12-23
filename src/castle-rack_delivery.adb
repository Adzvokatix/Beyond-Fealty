package body Castle.Rack_Delivery is
   use Equipment;
   function Contents (K : Rack_Load) return Tool is
     (case K is
         when Pails       => Bucket,
         when Timber      => raise Constraint_Error,
         when Roll_1 | Roll_2 => Builders_Roll,
         when Pick_Bundle => Pickaxe,
         when Spade_Bundle => Shovel,
         when Edge_Bundle => Sickle,
         when Axe_Bundle  => Axe,
         when Bow_Bundle  => Bow,
         when Spoon_Bundle => Ladle);

   procedure Advance (S : in out Shipment) is
   begin
      while S.Items (S.Next) = 0 loop
         if S.Next = Rack_Load'Last then
            S := (Phase => Installed, Target => S.Target, others => <>);
            return;
         end if;
         S.Next := Rack_Load'Succ (S.Next);
      end loop;
   end Advance;

   function Pack (Stock : Counts; Destination : Site; From : Site := (others => <>)) return Shipment is
      S : Shipment := (Phase => (if From.Base.Z = 0.0 then Unloading else Folding),
                       Origin => From, Target => Destination, others => <>);
      Left : Counts := Stock;
   begin
      for K in Rack_Load loop
         if K in Timber then
            S.Items (K) := 1;
         else
            declare
               T : constant Tool := Contents (K);
            begin
               S.Items (K) := (case K is
                                 when Pail_1 .. Pail_3 => Natural'Min (1, Left (T)),
                                 when Roll_1 => Natural'Min (3, Left (T)),
                                 when others => Left (T));
               Left (T) := Left (T) - S.Items (K);
            end;
         end if;
      end loop;
      Advance (S);
      return S;
   end Pack;

   function Packed (S : Shipment; T : Tool) return Natural is
      N : Natural := 0;
   begin
      if Pending (S) then
         for K in S.Next .. Rack_Load'Last loop
            if K not in Timber and then Contents (K) = T then
               N := N + S.Items (K);
            end if;
         end loop;
      end if;
      return N;
   end Packed;

   procedure Finish (S : in out Shipment) is
   begin
      S.Hand := S.Relief;
      S.Relief := 0;
      S.Loose := (0.0, 0.0, 0.0);
      S.Items (S.Next) := 0;
      Advance (S);
   end Finish;

   function Valid (S : Shipment; Stock : Counts) return Boolean is
   begin
      if S.Target.Base.Z <= 0.0 or else abs (Dot (S.Target.X, S.Target.X) - 1.0) > 0.001 then
         return False;
      elsif S.Phase = Installed then
         return S = Shipment'(Phase => Installed, Target => S.Target, others => <>);
      elsif not Pending (S) or else S.Items (S.Next) = 0
        or else (S.Phase in Folding | Moving) /= (S.Origin.Base.Z > 0.0)
        or else (S.Phase = Folding and then (S.Hand = 0 or else S.Loose.Z > 0.0 or else S.Next > Outer_Posts))
        or else abs (Dot (S.Origin.X, S.Origin.X) - 1.0) > 0.001
        or else (S.Loose.Z = 0.0 and then S.Loose /= Vec3'(0.0, 0.0, 0.0))
      then
         return False;
      end if;
      for K in Rack_Load loop
         if (K < S.Next and then S.Items (K) /= 0)
           or else (K in Timber and then K >= S.Next and then S.Items (K) /= 1)
           or else (K in Pail_1 .. Pail_3 and then S.Items (K) > 1)
           or else (K = Roll_1 and then S.Items (K) > 3)
         then
            return False;
         end if;
      end loop;
      return (for all T in Tool => Packed (S, T) <= Stock (T));
   end Valid;

   function Set_Down (Where : Site; K : Rack_Load) return Vec3 is
      Y : constant Vec3 := (-Where.X.Y, Where.X.X, 0.0);
      function Place (X, Depth, Z : Float) return Vec3 is
        (Where.Base + Where.X * X + Y * Depth + (0.0, 0.0, Z));
   begin
      case K is
         when Pails =>
            return Place (Rack_X (Bucket) + Float (Rack_Load'Pos (K)) * 0.30, -Rack_Y, 0.0);
         when Outer_Posts => return Place (-0.53, 0.03, 0.0);
         when Inner_Posts => return Place (-0.53, 0.26, 0.0);
         when Shelf_Kit   => return Place (-0.53, 0.145, 0.15);
         when Upper_Sill  => return Place (-0.53, 0.145, 0.20);
         when Lower_Sill  => return Place (-0.53, 0.145, 0.25);
         when others =>
            return Place (Rack_X (Contents (K)), -Rack_Y, Rack_Z - Rack_Grip (K));
      end case;
   end Set_Down;

   --  Centre a 21 cm pail between the sill (15 cm from the
   --  rack centre) and the nearest wall face (37.5 cm).
   function Pail_At (Where : Site; K : Pails) return Vec3 is
     (Set_Down (Where, K) - Vec3'(-Where.X.Y, Where.X.X, 0.0) * 0.1875);

   function Folded_At (Where : Site; K : Rack_Load) return Vec3 is
      Y : constant Vec3 := (-Where.X.Y, Where.X.X, 0.0);
      function Place (X, Depth, Z : Float) return Vec3 is
        (Where.Base + Where.X * X + Y * Depth + (0.0, 0.0, Z));
   begin
      --  Unstack from the top in the same order as at the wagon.
      case K is
         --  Keep them clear of both the descending sill and the
         --  resulting pile, just as when raising the frame.
         when Pails => return Pail_At (Where, K);
         when Outer_Posts => return Place (-0.53, 0.26, 0.15);
         when Inner_Posts => return Place (-0.53, 0.03, 0.15);
         when Shelf_Kit   => return Place (-0.53, 0.145, 0.10);
         when Upper_Sill  => return Place (-0.53, 0.145, 0.05);
         when Lower_Sill  => return Place (-0.53, 0.145, 0.0);
         when others =>
            declare
               I : constant Natural := Rack_Load'Pos (K) - Rack_Load'Pos (Roll_1);
            begin
               return Place ((if I mod 2 = 0 then -0.83 else 0.83), 0.63 + 0.38 * Float (I / 2), 0.0);
            end;
      end case;
   end Folded_At;
end Castle.Rack_Delivery;
