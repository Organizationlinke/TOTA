const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseKey = String.fromEnvironment('SUPABASE_KEY');
const appName = 'مطبخي';

bool get isConfigured => supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;
