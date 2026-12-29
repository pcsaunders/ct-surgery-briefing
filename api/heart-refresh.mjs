import { makeHeartHandlers } from '../lib/heart/handlers.mjs';
import { heartStore } from '../lib/heart/store.mjs';

export default makeHeartHandlers(heartStore).refresh;
