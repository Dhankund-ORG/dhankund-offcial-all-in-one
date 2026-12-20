"use client";

import Link from "next/link";
import Image from "next/image";
import { usePathname } from "next/navigation";
import { useState } from "react";

const navItems = [
  { href: "/", label: "Home" },
  { href: "/blog", label: "Blog" },
  { href: "/about", label: "About Us" },
  { href: "/career", label: "Career" },
  { href: "/contact", label: "Contact" },
  { href: "/privacy", label: "Privacy Policy" },
  { href: "/terms", label: "Terms" },
];

const playStoreUrl =
  "https://play.google.com/store/apps/details?id=com.dhankund.banker";

function isActive(pathname: string, href: string) {
  if (href === "/") return pathname === "/";
  return pathname === href || pathname.startsWith(`${href}/`);
}

export default function Navbar() {
  const [isOpen, setIsOpen] = useState(false);
  const pathname = usePathname();

  return (
    <header className="sticky top-0 z-50 bg-white/80 backdrop-blur-md border-b border-slate-200 shadow-sm">
      <div className="container mx-auto px-6 py-4 flex justify-between items-center">
        <Link
          href="/"
          className="text-primary flex items-center gap-3 min-w-0"
          aria-label="Dhankund Global Private Limited home"
        >
          <Image
            src="/images/dhankund-logo-96.png"
            alt="Dhankund Global Private Limited logo"
            width={44}
            height={44}
            className="w-11 h-11 object-contain rounded-full shadow-sm flex-shrink-0"
            priority
            unoptimized
          />
          <span className="flex flex-col leading-tight min-w-0">
            <span className="text-sm sm:text-base lg:text-lg font-extrabold tracking-tight text-primary uppercase truncate">
              DHANKUND GLOBAL PRIVATE LIMITED
            </span>
            <span className="text-[10px] sm:text-[11px] font-semibold tracking-wide text-slate-500 uppercase truncate">
              Corporate DSA &amp; All-India Loan Network
            </span>
          </span>
        </Link>

        {/* Desktop Menu */}
        <nav
          aria-label="Main navigation"
          className="hidden md:flex space-x-7 items-center font-medium text-slate-700"
        >
          {navItems.map((item) => {
            const active = isActive(pathname, item.href);
            return (
              <Link
                key={item.href}
                href={item.href}
                aria-current={active ? "page" : undefined}
                className={
                  active
                    ? "text-primary font-semibold"
                    : "hover:text-accent transition-colors"
                }
              >
                {item.label}
              </Link>
            );
          })}
          <Link
            href="/partner"
            className="px-3.5 py-2 text-sm font-semibold rounded-lg border border-primary text-primary hover:bg-primary hover:text-white transition-colors whitespace-nowrap"
          >
            Partner Login
          </Link>
          <a
            href={playStoreUrl}
            target="_blank"
            rel="noopener noreferrer"
            className="btn-primary px-4 py-2 text-sm rounded-lg shadow-none hover:shadow-md inline-flex items-center gap-2"
          >
            <svg className="w-4 h-4 flex-shrink-0" fill="currentColor" viewBox="0 0 24 24" aria-hidden="true">
              <path d="M3.609 1.814L13.792 12l-10.183 10.186c-.166-.112-.314-.265-.432-.452L.15 13.351C-.05 13.003-.05 10.997.15 10.65L3.177 2.266c.118-.187.266-.34.432-.452zM15.419 13.627l4.088 2.378c1.332.775 1.332 2.035 0 2.81l-2.022 1.177-7.986-7.985 5.92-5.92zM15.419 10.373L9.5 4.453l7.986-7.985 2.022 1.177c1.332.775 1.332 2.035 0 2.81l-4.088 2.378zM14.61 12l2.366-2.366L21.5 12l-4.524 2.366L14.61 12z" />
            </svg>
            Get App
          </a>
        </nav>

        {/* Mobile Menu Toggle */}
        <button
          type="button"
          className="md:hidden text-slate-700 p-2 -mr-2 rounded-lg hover:bg-slate-100"
          onClick={() => setIsOpen((open) => !open)}
          aria-label={isOpen ? "Close menu" : "Open menu"}
          aria-expanded={isOpen}
          aria-controls="mobile-menu"
        >
          <svg
            className="w-6 h-6"
            fill="none"
            stroke="currentColor"
            viewBox="0 0 24 24"
            xmlns="http://www.w3.org/2000/svg"
            aria-hidden="true"
          >
            {isOpen ? (
              <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M6 18L18 6M6 6l12 12" />
            ) : (
              <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M4 6h16M4 12h16M4 18h16" />
            )}
          </svg>
        </button>
      </div>

      {/* Mobile Menu */}
      {isOpen && (
        <nav
          id="mobile-menu"
          aria-label="Mobile navigation"
          className="md:hidden bg-white border-b border-slate-200 px-6 py-4 flex flex-col space-y-4 font-medium text-slate-700 shadow-lg"
        >
          {navItems.map((item) => {
            const active = isActive(pathname, item.href);
            return (
              <Link
                key={item.href}
                href={item.href}
                onClick={() => setIsOpen(false)}
                aria-current={active ? "page" : undefined}
                className={active ? "text-primary font-semibold" : "hover:text-accent"}
              >
                {item.label}
              </Link>
            );
          })}
          <Link
            href="/partner"
            onClick={() => setIsOpen(false)}
            className="px-4 py-2.5 text-sm font-semibold rounded-lg border border-primary text-primary hover:bg-primary hover:text-white text-center transition-colors"
          >
            Partner Login (DSA / Banker / Connector)
          </Link>
          <a
            href={playStoreUrl}
            target="_blank"
            rel="noopener noreferrer"
            onClick={() => setIsOpen(false)}
            className="btn-primary px-4 py-2.5 text-sm rounded-lg text-center flex items-center justify-center gap-2 mt-2"
          >
            <svg className="w-4 h-4 flex-shrink-0" fill="currentColor" viewBox="0 0 24 24" aria-hidden="true">
              <path d="M3.609 1.814L13.792 12l-10.183 10.186c-.166-.112-.314-.265-.432-.452L.15 13.351C-.05 13.003-.05 10.997.15 10.65L3.177 2.266c.118-.187.266-.34.432-.452zM15.419 13.627l4.088 2.378c1.332.775 1.332 2.035 0 2.81l-2.022 1.177-7.986-7.985 5.92-5.92zM15.419 10.373L9.5 4.453l7.986-7.985 2.022 1.177c1.332.775 1.332 2.035 0 2.81l-4.088 2.378zM14.61 12l2.366-2.366L21.5 12l-4.524 2.366L14.61 12z" />
            </svg>
            Get App
          </a>
        </nav>
      )}
    </header>
  );
}
