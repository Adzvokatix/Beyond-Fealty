with Castle.Deer_Ranges;

package body Castle.Deer_Sight is
   package H renames Castle.Herds;
   package Land renames Castle.Deer_Habitat;
   package Ranges renames Castle.Deer_Ranges;

   type Group_Members is array (Land.Member_Id) of Sighting;
   type Family is record
      Id : Natural := 0;
      Members : Group_Members;
   end record;
   Visible : array (1 .. Max_Groups) of Family;
   Top : Natural := 0;

   procedure Clear is
   begin
      for F of Visible loop
         F.Id := 0;
      end loop;
      Top := 0;
   end Clear;

   procedure Survey (X, Y, Radius : Float; Hours : Long_Float;
                     Available : access function (P : Vec3) return Boolean := null) is
      type Candidate is record
         Id : Land.Site_Id;
         D2 : Float;
      end record;
      Chosen : array (Visible'Range) of Candidate;
      N : Natural := 0;

      procedure Consider (Id : Land.Site_Id) is
         P : constant Vec3 := Ranges.Centre (Id);
         D2 : constant Float := (P.X - X) ** 2 + (P.Y - Y) ** 2;
         At_N : Positive := N + 1;
      begin
         if H.In_Contact (Id) then
            return;
         end if;
         while At_N > 1 and then Chosen (At_N - 1).D2 > D2 loop
            if At_N <= Max_Groups then
               Chosen (At_N) := Chosen (At_N - 1);
            end if;
            At_N := At_N - 1;
         end loop;
         if At_N <= Max_Groups then
            Chosen (At_N) := (Id, D2);
            N := Natural'Min (N + 1, Max_Groups);
         end if;
      end Consider;

      function Wanted (Id : Natural) return Boolean is
        (for some I in 1 .. N => Chosen (I).Id = Id);

      procedure Show (Id : Land.Site_Id) is
         Slot : Positive := 1;
         Next : Family;
      begin
         for I in Visible'Range loop
            if Visible (I).Id = Id then
               Slot := I;
               exit;
            elsif Visible (I).Id = 0 then
               Slot := I;
            end if;
         end loop;
         Visible (Slot).Id := 0;
         Next.Id := Id;
         for I in Land.Member_Id loop
            declare
               A : constant Ranges.Animal := Ranges.At_Hour (Id, I, Hours);
            begin
               --  As for contact, defer the whole family if a frame
               --  now stands where one of its members would graze.
               if H.In_Building (A.Feet.X, A.Feet.Y)
                 or else (Available /= null and then not Available (A.Feet))
               then
                  return;
               end if;
               Next.Members (I) :=
                 (Present => True, Seed => A.Seed, Feet => A.Feet, Facing => A.Facing,
                  Kind => Ranges.Class_At (A.Male, A.Born, Hours), Activity => A.Act,
                  Size => Land.Initial_Size, Alarmed => False);
            end;
         end loop;
         Visible (Slot) := Next;
         Top := Natural'Max (Top, Slot);
      end Show;
   begin
      Top := 0;
      if not H.World_Deer or else Radius <= 0.0 then
         Clear;
         return;
      end if;
      Ranges.Nearby (X, Y, Float'Min (Radius, Look_M), Consider'Access);
      --  A change in distance order must not retarget a held tooltip.
      for F of Visible loop
         if F.Id /= 0 and then not Wanted (F.Id) then
            F.Id := 0;
         end if;
      end loop;
      for I in 1 .. N loop
         Show (Chosen (I).Id);
      end loop;
   end Survey;

   function Last return Natural is
     (if Top = 0 then H.Deer_Slots else H.Max_Deer + Top * Land.Initial_Size);

   function Present (K : Positive) return Boolean is
     (if K <= H.Max_Deer then K <= H.Deer_Slots and then H.Alive (K)
      else K <= Last and then H.World_Deer and then
        Visible ((K - H.Max_Deer - 1) / Land.Initial_Size + 1).Id /= 0);

   function Read (K : Positive; Blend : Float := 1.0) return Sighting is
   begin
      if not Present (K) then
         return (others => <>);
      elsif K <= H.Max_Deer then
         return (Present => True, Seed => H.Seed_Of (K), Feet => H.Where (K, Blend),
                 Facing => H.Facing (K), Kind => H.Class_Of (K), Activity => H.Doing (K),
                 Size => H.In_Herd (H.Herd_Of (K)), Alarmed => H.In_Panic (K));
      else
         declare
            J : constant Natural := K - H.Max_Deer - 1;
         begin
            return Visible (J / Land.Initial_Size + 1).Members (J mod Land.Initial_Size + 1);
         end;
      end if;
   end Read;
end Castle.Deer_Sight;
