import { makeHandlers } from '../lib/handlers.mjs';
import { supabaseStore } from '../lib/store.mjs';

export default makeHandlers(supabaseStore).feedback;
