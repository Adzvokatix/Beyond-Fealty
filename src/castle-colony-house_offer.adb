separate (Castle.Colony)
function House_Offer (I : Positive) return Natural is
   M : Member renames Band (I);
   H : constant Natural := (if M.Site in 1 .. N_Houses and then not Houses (M.Site).Built then M.Site else 0);
   By : constant Skill_Kind := Trade_Skill (Builder);     --  (the skill a house's builder is taken by: the ladder's)

   --  The best at building of the foresters with no house to build takes
   --  one (of equals, the first), while there are fewer builders than the
   --  most there may be.  The carpenter builds none, and is not one of them
   --  (Carpenter_Aside: counted, it held off a forester less good at building,
   --  and one as good as the best held off them all).
   function Builders_Now return Natural is
      N : Natural := 0;
   begin
      for J in 1 .. N_Members loop
         if not Band (J).Is_Dead and then Band (J).Site /= 0 then
            N := N + 1;
         end if;
      end loop;
      return N;
   end Builders_Now;
   function Best_Free_Builder return Boolean is
     ((Builders_Cap = 0 or else Builders_Now < Builders_Cap)
      and then
      (for all J in 1 .. N_Members =>
         J = I or else Band (J).Is_Dead or else not May_Hold (J, Builder) or else Band (J).Site /= 0
         or else not (Band (J).Gear (EQ.Builders_Roll) or else (Task_Tools and then Available (EQ.Builders_Roll)))
         or else (M.Gear (EQ.Axe) and then Band (J).Why = Kit_Short)
         or else (Carp_Aside_On and then Is_Carpenter (J))
         or else (M.Build_First and then not Band (J).Build_First)        --  (one set to building before one not)
         or else (Band (J).Build_First = M.Build_First
                  and then (Band (J).Skill (By) < M.Skill (By)
                            or else (Band (J).Skill (By) = M.Skill (By) and then J > I)))));

   --  How far on a house is: nothing while its ground is being made ready,
   --  then by the blocks of it laid.  (A granary's ground is marked out and no more: that is nothing done yet.)
   function On_By (K : Positive) return Natural is
     (if not Houses (K).Pad_Done or else (Is_Granary (Houses (K).F) and then Houses (K).Placed = 0) then 0
      else 1 + Houses (K).Placed);
   --  How much of a house is still to lay, in blocks of its blueprint (all of it while its ground is made ready).
   function Left_Of (K : Positive) return Natural is
     (if not Houses (K).Pad_Done then Houses (K).Total
      elsif Houses (K).Total > Houses (K).Placed then Houses (K).Total - Houses (K).Placed else 0);
   function Further_On (A, B : Positive) return Boolean is (On_By (A) > On_By (B));

begin
   --  The house it builds: the one furthest on of those nobody is
   --  building, and its own if that is not behind them.  A house left half
   --  built (its builder sent to other work, or dead) is taken up before
   --  one barely begun, so its builder's own goes back to whoever is free
   --  (John, 2026-11-13: "I then sent him back to cooking mid build and it
   --  didn't free up the assignment for the build": the other forester was
   --  levelling the ground of a third hovel, and kept at it).
   declare
      Best, Team : Natural := 0;
   begin
      for K in 1 .. N_Houses loop
         if K /= H and then not Houses (K).Built and then Builder_Of (K) = 0 and then not Failed (M, Site_Fail + K)
           and then not (Houses (K).Raze and then Has_Residents (K))
           and then (Best = 0 or else Further_On (K, Best))
         then
            Best := K;
         end if;
      end loop;
      if Work_Crews then
         if H /= 0 and then (not Helping (I) or else Shared_Stage (Houses (H))) then
            --  Keep a pair together through a change of course. Rescue a
            --  more advanced site if its last builder was reassigned.
            return (if Best /= 0 and then Further_On (Best, H) then Best else H);
         elsif H = 0 and then not Best_Free_Builder then
            return 0;
         end if;

         --  A vacant plot of equal progress can wait. Finish a frame
         --  together before opening another, with room to work on each.
         for K in 1 .. N_Houses loop
            if K /= H and then not Houses (K).Built and then Shared_Stage (Houses (K))
              and then not Failed (M, Site_Fail + K)
              --  A single catcher beside the lead. Keep an incoming
              --  helper from taking over a ladder by roster priority.
              and then (not Houses (K).Raze or else
                          (I > Builder_Of (K) and then not Has_Residents (K)))
              and then Builders_At (K) in 1 .. (if Houses (K).Raze then 1
                                               elsif Houses (K).Total > Help_Over_B then Help_Most else 1)
              and then (Team = 0 or else Further_On (K, Team))
            then
               Team := K;
            end if;
         end loop;
         return (if Team = 0 or else (Best /= 0 and then Further_On (Best, Team)) then Best else Team);
      end if;

      if H > 0 then
         if Best > 0 and then (Further_On (Best, H) or else Helping (I)) then
            return Best;
         elsif Helping (I) and then (not Help_On or else Roof_Next (Houses (H))) then
            return 0;
         end if;
         return H;
      else
         if Best = 0 and then Help_On and then Best_Free_Builder then
            --  no house without a builder: to the one being built with the most still to do, if that is much
            for K in 1 .. N_Houses loop
               if not Houses (K).Built and then not Houses (K).Raze and then Builder_Of (K) /= 0
                 and then not Failed (M, Site_Fail + K) and then not Roof_Next (Houses (K))
                 and then Houses (K).End_Frame.Blocks = 0
                 and then Houses (K).Total > Help_Over_B and then Builders_At (K) <= Help_Most
                 and then (Best = 0 or else Left_Of (K) > Left_Of (Best))
               then
                  Best := K;
               end if;
            end loop;
         end if;
         return (if Best /= 0 and then Best_Free_Builder then Best else 0);
      end if;
   end;
end House_Offer;
