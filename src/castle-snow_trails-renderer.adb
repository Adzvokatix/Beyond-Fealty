with Ada.Text_IO;
with Castle.GL; use Castle.GL;

package body Castle.Snow_Trails.Renderer is
   use type UInt;

   Buffer : UInt := 0;
   Transfers, Sent : Long_Long_Integer := 0;

   procedure Put (Offset, Bytes : Natural; Data : System.Address) is
   begin
      Named_Buffer_Sub_Data (Buffer, Intptr (Offset), Sizeiptr (Bytes), Data);
      Transfers := Transfers + 1;
      Sent := Sent + Long_Long_Integer (Bytes);
   end Put;

   procedure Bind is
   begin
      if Buffer = 0 then
         Create_Buffers (1, Buffer);
         Named_Buffer_Storage (Buffer, Sizeiptr (Buffer_Bytes), System.Null_Address, Dynamic_Storage_Bit);
      end if;
      Upload (Put'Access);
      Bind_Buffer_Base (Shader_Storage_Buffer, 15, Buffer);
   end Bind;

   procedure Report is
   begin
      Ada.Text_IO.Put_Line ("snow tracks:" & Active_Tiles'Image & " tiles," & Transfers'Image
                            & " transfers," & Sent'Image & " bytes sent");
   end Report;
end Castle.Snow_Trails.Renderer;
