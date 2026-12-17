/// Tracks whether [Supabase.initialize] completed successfully in this process.
///
/// This is set once by `main()` before the widget tree starts. Feature
/// providers use it to avoid touching `Supabase.instance` when the client is
/// unavailable (unconfigured build or failed initialization).
class SupabaseBootstrap {
  const SupabaseBootstrap._();

  static bool initialized = false;
}
