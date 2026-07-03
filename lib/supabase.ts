import { createBrowserClient } from '@supabase/ssr'
export function supabase(){const u=process.env.NEXT_PUBLIC_SUPABASE_URL,k=process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;if(!u||!k)return null;return createBrowserClient(u,k)}
export type Court={id:string;name:string;description:string|null;location:string;hourly_rate:number;image_url:string|null;surface:string;is_active:boolean}
export type Slot={id:string;court_id:string;slot_date:string;start_time:string;end_time:string;is_available:boolean}
