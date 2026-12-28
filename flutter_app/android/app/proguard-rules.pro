# ExtraFieldUtils registers the ZIP field implementations reflectively when
# extracting the bundled runtime. R8 otherwise removes their empty constructors.
-keep class org.apache.commons.compress.archivers.zip.** implements org.apache.commons.compress.archivers.zip.ZipExtraField {
    public <init>();
}
