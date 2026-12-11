import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The initialised client. `Supabase.initialize` runs in `main()`, so reading
/// this provider before that completes is a programming error, not a state to
/// handle.
final supabaseClientProvider = Provider<SupabaseClient>(
  (ref) => Supabase.instance.client,
);

/// Where the PKCE verifier of the last auth email waits for its link: the
/// store `main()` gives `Supabase.initialize`, so the auth repository can put
/// a verifier back (#639). Created on first read; tests override the provider.
final pkceStorage = SharedPreferencesGotrueAsyncStorage();

final pkceStorageProvider = Provider<GotrueAsyncStorage>((ref) => pkceStorage);
