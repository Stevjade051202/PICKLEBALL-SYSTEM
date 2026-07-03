'use client';
import Link from 'next/link';
import { CalendarDays, Menu, X } from 'lucide-react';
import { useState } from 'react';

export function Header(){
  const [open,setOpen]=useState(false);
  const goHome=()=>{setOpen(false);window.scrollTo({top:0,behavior:'smooth'})};
  const goToBooking=()=>{setOpen(false);document.getElementById('book')?.scrollIntoView({behavior:'smooth',block:'start'})};
  return <header className="sticky top-0 z-50 border-b border-black/5 bg-cream/90 backdrop-blur-xl">
    <div className="mx-auto flex h-16 max-w-7xl items-center justify-between gap-2 px-3 sm:h-20 sm:px-5">
      <Link href="/" className="flex min-w-0 items-center gap-2 text-lg font-black sm:text-xl"><span className="grid h-9 w-9 shrink-0 place-items-center rounded-full sm:h-10 sm:w-10 bg-ink text-lime"><CalendarDays size={20}/></span><span className="hidden min-[350px]:inline">BookMe<span className="text-court">.</span></span></Link>
      <nav className="hidden items-center gap-7 text-sm font-bold md:flex">
        <button type="button" className="transition hover:text-court" onClick={goHome}>Home</button>
        <button type="button" className="transition hover:text-court" onClick={goToBooking}>Find a Court</button>
        <button type="button" className="lime !px-5 !py-2.5" onClick={goToBooking}>Book Now</button>
      </nav>
      <div className="flex shrink-0 items-center gap-1.5 md:hidden"><button type="button" className="lime !px-3 !py-2 text-xs sm:!px-4 sm:text-sm" onClick={goToBooking}>Book Now</button><button type="button" aria-label="Toggle menu" aria-expanded={open} className="grid h-10 w-10 place-items-center rounded-full sm:h-11 sm:w-11 transition hover:bg-black/5" onClick={()=>setOpen(!open)}>{open?<X/>:<Menu/>}</button></div>
    </div>
    {open&&<nav className="grid gap-1 border-t bg-white p-3 font-bold shadow-xl md:hidden">
      <button type="button" className="rounded-xl p-3 text-left hover:bg-black/5" onClick={goHome}>Home</button>
      <button type="button" className="rounded-xl p-3 text-left hover:bg-black/5" onClick={goToBooking}>Find a Court</button>
      <button type="button" className="lime justify-center" onClick={goToBooking}>Book Now</button>
    </nav>}
  </header>
}
export function Footer(){return <footer className="mt-20 bg-ink px-5 py-10 text-white"><div className="mx-auto flex max-w-7xl flex-col gap-2 text-center sm:flex-row sm:justify-between sm:text-left"><b>BookMe<span className="text-lime">.</span></b><span className="text-sm text-white/50">More play. Less planning.</span></div></footer>}
