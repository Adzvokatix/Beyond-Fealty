separate (Castle.Colony)
function Ground_Target (I, H : Positive; Dig, Wall : Site_Flags; Sum : Site_Sums) return Ground_Offer is
   M : Member renames Band (I);
   V : Ground_Offer;
   Best_B : Natural := Natural'Last;
   Best_D : Float := Float'Last;
begin
   for P in Dig'Range loop
      --  No safe stance across the lane need not strand a sound
      --  house. Keep required work on its own plot mandatory.
      if (Dig (P) or else Wall (P)) and then not (Far_Bank (H, P) and then Failed (M, Site_Patch_Fail + P)) then
         V.Any := True;
         if Wall (P) and then Houses (H).Lying (Stone) = 0 then
            V.Needs_Stone := True;
         elsif (not Dig (P) or else Far_Bank (H, P) or else Can_Dig (M)) and then not Failed (M, Site_Patch_Fail + P)
           and then not (for some J in 1 .. N_Members =>
                           J /= I and then not Castle.Colony.Band (J).Is_Dead and then Castle.Colony.Band (J).Site = H
                           and then Castle.Colony.Band (J).Site_Patch = P)
         then
            declare
               Cx : constant Float := Sum (P).X / Sum (P).Z;
               Cy : constant Float := Sum (P).Y / Sum (P).Z;
               --  At the opposite bank aim at the wall itself. The
               --  house paying for it may be a full flight below it.
               C : constant Vec3 :=
                 (Cx, Cy, (if not Far_Bank (H, P) then Pad_Z (Houses (H).F)
                           elsif Dig (P) then 0.25 * Float (Top_By (B (Cx), B (Cy), Houses (H).F.Pad - 1) + 1)
                           else 0.25 * Float (Stone_Face (H, P).Row)));
               --  (a storehouse's ground: down the stair of its way in from the path, then
               --  outward over its floor from the stair's foot, by how far that is to walk when
               --  all is made: what is dug so far always has its way out)
               --  (worked there and back: its rows a metre of that order deep, and within a row
               --  the nearest to where it stands; --no-zigzag: every row from its same end)
               F : CB.House renames Houses (H).F;
               Store : constant Boolean := Is_Store (F);
               --  Open a turned house's approach first. A row begun
               --  at its far end can leave the digger below the road
               --  with no way back to the door stair.
               From_Door : constant Boolean := Dig_From_Door and then F.Turn /= 0 and then not Store;
               Door : constant Vec3 := Drawn_Point (F, Float (Way_Lo (F) + Way_Hi (F)) * 0.5, -Float (F.Door_Run));
               D : constant Float :=
                 (if From_Door then Flat_Dist (C, Door)
                  elsif Store and then not Zigzag_On then Yard_Order (F, C) else Flat_Dist (C, M.Pos));
               Band : constant Natural :=
                 (if From_Door then 0
                  elsif not Store then Patch_Band (P)
                  elsif Zigzag_On
                  then Natural (Float'Floor (Float'Max (0.0, Yard_Order (Houses (H).F, C) + 64.0) / 4.0))
                  else 0);
            begin
               if (Band < Best_B or else (Band = Best_B and then D < Best_D))
                 and then not Waiting_For_Clearance (C, 1.25)
               then
                  Best_B := Band;
                  Best_D := D;
                  V.Patch := P;
                  V.Centre := C;
               end if;
            end;
         end if;
      end if;
   end loop;
   return V;
end Ground_Target;
