# wxPerl export example

This sample represents a direct Perl export from a visual designer. The entry point and click handler are handwritten. The designer can replace `lib/Demo/Frame.pm` to update the layout. The PNG lives in `share/images` and is loaded by absolute path from source or from the packaged resources.

1. Copy this directory to a writable working folder. Select its `app.pl` on Martha’s **Package Application** tab. For an archive handoff, ZIP the directory and use **File → Import Project Source…** once.
2. Launch Martha from the Strawberry Perl you want to package with. Use **Test Source** with **Test from an empty folder** checked. Verify that the image appears and the button changes the label.
3. Use **Build EXE**, **Test EXE**, and **Create Portable ZIP**. On **Inno Setup**, choose per-user scope, use **Update Preview**, and save the Martha project after it assigns the AppId. Use **Build Installer**.
4. Keep the same working folder for the next release. Change the generated frame, reopen the saved project, advance the version, regenerate the Makefile, rebuild, and update the installer preview. Keep the same AppId and scope.
