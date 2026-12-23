separate (Castle.Colony)
package body Step_Tethers is
   function Parked (J : Natural) return Boolean is
     (J in 1 .. N_Carts and then Carts (J).Set and then not Carts (J).Bound
      and then not Carts (J).Towed and then not Clearing (J) and then not In_Stable_Yard (Carts (J).P));

   function Floor_At (P : Vec3; Z : Float) return Float is
      X : constant Integer := B (P.X);
      Y : constant Integer := B (P.Y);
      G : constant Integer := Top_By (X, Y, B (Z) - 1);
   begin
      if G < 0 or else abs (G + 1 - B (Z)) > 2
        or else (for some H in G + 1 .. G + 7 => Mat (X, Y, H) not in Air | Tall_Grass | Wild_Grain | Wild_Vegetables)
      then
         return -1.0;
      end if;
      return Float (G + 1) * 0.25;
   end Floor_At;

   function Space (P : Vec3) return Boolean is
     (Zone_Of_Block (B (P.X), B (P.Y)) = 0 and then not Near_Path (P.X, P.Y, 0.65)
      and then not Cart_On_Block (B (P.X), B (P.Y), Margin => 4)
      and then House_On (P.X, P.Y) = 0 and then not At_Pitch_Post (P) and then not By_Canvas (P));

   function Open_Walk (K : Positive; P, Q : Vec3) return Boolean is
      R : Vec3 := P;
      D : Float := Flat_Dist (P, Q);
      Step : constant Float := Horse_Walk_M * Tick_S;
      Z : Float := P.Z;
   begin
      for J in 1 .. N_Horses loop
         if J /= K and then Horses (J).Here
           and then (Seg_Dist (Horses (J).P, (A => P, B => Q, others => <>)) < 2.02
                     or else ((Horses (J).Rail > 0 or else Horses (J).Stepping_Aside)
                              and then Seg_Dist (Horses (J).Stand, (A => P, B => Q, others => <>)) < 2.02))
         then
            return False;
         end if;
      end loop;
      --  Walk the same steps as the horse. Coarser samples can
      --  approve a line that clips a corner on the very next tick.
      while D > Step loop
         R := R + (Q - R) * (Step / D);
         Z := Floor_At (R, Z);
         if Z < 0.0 or else Cart_On_Block (B (R.X), B (R.Y), Margin => 3)
           or else House_On (R.X, R.Y) > 0 or else By_Canvas (R)
         then
            return False;
         end if;
         D := Flat_Dist (R, Q);
      end loop;
      return True;
   end Open_Walk;

   --  A bush or rock can separate two clear posts. Allow a single
   --  turn, checking both legs before setting out or reserving either.
   function Approach (K : Positive; P, Q : Vec3; Via : out Vec3) return Boolean is
      D : constant Vec3 := Q - P;
      Side : constant Vec3 := Normalize ((-D.Y, D.X, 0.0));
   begin
      Via := Q;
      if Open_Walk (K, P, Q) then
         return True;
      end if;
      for Width in 1 .. 3 loop
         for Left in Boolean loop
            for Bend in -1 .. 1 loop
               Via := (P + Q) * 0.5 + D * (0.45 * Float (Bend)) + Side * (Float (Width) * (if Left then 0.85 else -0.85));
               Via.Z := Floor_At (Via, P.Z);
               if Via.Z >= 0.0 and then Space (Via)
                 and then Open_Walk (K, P, Via) and then Open_Walk (K, Via, Q)
               then
                  return True;
               end if;
            end loop;
         end loop;
      end loop;
      return False;
   end Approach;

   procedure Find_Post (K : Positive; Except : Natural := 0) is
      H : Horse_Rec renames Horses (K);
      --  A pull across a new yard can take the only free post to
      --  its far side. Include room at both ends for the lead and
      --  the horse. Keep the short search while the carts arrive.
      Best : Float := (if Camp_Built then Float (Cart_Search_M) + 8.0 else 13.0);
   begin
      for J in 1 .. N_Carts loop
         if J /= Except and then Parked (J) and then Flat_Dist (H.P, Carts (J).P) < Best + 4.0 then
            for Post in 1 .. 4 loop
               if (for all L in 1 .. N_Horses => Horses (L).Rail /= J or else Horses (L).Corner /= Post) then
                  --  Beside a road there may be room for two horses
                  --  only if one stands slightly inboard of its post.
                  for Arc in 1 .. 7 loop
                     declare
                        Knot : constant Vec3 := Post_Of (J, Post);
                        --  Fan out from the end towards the side. Stay
                        --  wide of the two shafts on the front corners.
                        Angle : constant Float := Float (Arc) * Ada.Numerics.Pi / 12.0;
                        A : constant Float := Carts (J).Turn +
                          (if Post mod 2 = 1 then 1.0 else -1.0) * (if Post <= 2 then Angle else Ada.Numerics.Pi - Angle);
                        Outward : constant Vec3 := (Cos (A), Sin (A), 0.0);
                        Q : Vec3 := Knot + Outward * 2.50;
                        Via : Vec3;
                        Cost : constant Float := Flat_Dist (H.P, Q)
                          + (if K <= Max_Carts and then K /= J then 2.0 else 0.0)
                          + (if Arc >= 6 then 1.85 * Float (Arc - 5) else 0.0);
                     begin
                        if Cost < Best and then (Post > 2 or else Arc >= 2) then
                           Q.Z := Floor_At (Q, Carts (J).P.Z);
                           if Q.Z >= 0.0 and then Space (Q)
                             and then (for all Side in -1 .. 1 =>
                               (Space (Q + Outward * (Float (Side) * 1.1))
                                and then Floor_At (Q + Outward * (Float (Side) * 1.1), Q.Z) >= 0.0))
                             and then Approach (K, H.P, Q, Via)
                           then
                              Best := Cost;
                              H.Rail := J;
                              H.Corner := Post;
                              H.Stand := Q;
                              H.Goal := Via;
                           end if;
                        end if;
                     end;
                  end loop;
               end if;
            end loop;
         end if;
      end loop;
   end Find_Post;

   --  Every horse sharing that rail needs its own way to a post.
   --  Reserve all the replacement posts before anybody moves.
   function Free_Rail (Cart, Draft : Positive) return Boolean is
      Was : constant array (Horses'Range) of Horse_Rec := [for H of Horses => H];
   begin
      for J in 1 .. N_Horses loop
         if J /= Draft and then Horses (J).Rail = Cart then
            Find_Post (J, Except => Cart);
            if Horses (J).Rail = Cart then
               for L in 1 .. N_Horses loop
                  Horses (L) := Was (L);
               end loop;
               return False;
            end if;
         end if;
      end loop;
      return True;
   end Free_Rail;

   --  Keep the old ground under the horse until there is a safe way
   --  to the new stand. Its first target can be the bend of the walk.
   function Clear_Stand (K : Positive; Q : Vec3) return Boolean is
      H : Horse_Rec renames Horses (K);
      Via : Vec3;
   begin
      if not Approach (K, H.P, Q, Via) then
         return False;
      end if;
      H.Rail := 0;
      H.Stepping_Aside := True;
      H.Stand := Q;
      H.Goal := Via;
      return True;
   end Clear_Stand;

   procedure Walk is
      --  Give each horse a short return walk from the verge or shafts.
      --  Keep its post reserved during the walk. Pick only after the
      --  teams have passed and leave the unloading sides accessible.
      Survey : constant Boolean := Tick_N mod Tick_Hz = 7
        and then (for all T of Trains => T.Leader = 0)
        and then (for all J in 1 .. N_Carts => not Clearing (J));
   begin
      for K in 1 .. N_Horses loop
         declare
            H : Horse_Rec renames Horses (K);
         begin
            if not H.Here or else H.Cart > 0 or else H.Rider > 0 or else H.Night > 0
              or else (for some T of Trains => T.Leader > 0 and then T.Horse = K)
              or else In_Stable (K)
            then
               H.Rail := 0;
               H.Stepping_Aside := False;
            elsif H.Rail > 0 and then (not Parked (H.Rail) or else (Survey and then not Space (H.Stand))) then
               H.Rail := 0;
            else
               if H.Rail = 0 and then not H.Stepping_Aside and then Survey then
                  Find_Post (K);
               end if;
               if (H.Rail > 0 or else H.Stepping_Aside) and then H.P /= H.Stand then
                  declare
                     D : constant Float := Flat_Dist (H.P, H.Goal);
                     Step : constant Float := Horse_Walk_M * Tick_S;
                     Next : Vec3;
                  begin
                     if D <= Step then
                        H.P := H.Goal;
                        H.Goal := H.Stand;
                        if H.P = H.Stand and then H.Stepping_Aside then
                           H.Stepping_Aside := False;
                        elsif H.P = H.Stand then
                           H.Turn := Heading_Of (Post_Of (H.Rail, H.Corner) - H.P, H.Turn);
                        end if;
                     else
                        Next := H.P + (H.Goal - H.P) * (Step / D);
                        Next.Z := Floor_At (Next, H.P.Z);
                        if Next.Z < 0.0 or else (for some J in 1 .. N_Horses =>
                               J /= K and then Horses (J).Here and then Flat_Dist (Next, Horses (J).P) < 2.02)
                        then
                           H.Rail := 0;
                           H.Stepping_Aside := False;
                        else
                           H.Turn := Heading_Of (Next - H.P, H.Turn);
                           H.P := Next;
                        end if;
                     end if;
                  end;
               end if;
            end if;
         end;
      end loop;
   end Walk;
end Step_Tethers;
