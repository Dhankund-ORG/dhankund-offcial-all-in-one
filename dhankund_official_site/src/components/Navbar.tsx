"use client";

import Link from "next/link";
import Image from "next/image";
import { usePathname } from "next/navigation";
import { useEffect, useRef, useState } from "react";

const navItems = [
  { href: "/", label: "Home" },
  { href: "/locations", label: "Locations" },
  { href: "/blog", label: "Blog" },
  { href: "/about", label: "About Us" },
  { href: "/career", label: "Career" },
  { href: "/work-from-home", label: "Work From Home" },
];

const contactSubItems = [
  { href: "/contact", label: "Contact Us", desc: "Office address, phone & enquiry form" },
  { href: "/privacy", label: "Privacy Policy", desc: "How we protect your personal data" },
  { href: "/terms", label: "Terms & Conditions", desc: "Usage terms & service guidelines" },
];

const playStoreUrl =
  "https://play.google.com/store/apps/details?id=com.dhankund.banker";

function isActive(pathname: string, href: string) {
  if (href === "/") return pathname === "/";
  return pathname === href || pathname.startsWith(`${href}/`);
}

export default function Navbar() {
  const [isOpen, setIsOpen] = useState(false);
  const [contactMenuOpen, setContactMenuOpen] = useState(false);
  const [mobileContactOpen, setMobileContactOpen] = useState(false);
  const dropdownRef = useRef<HTMLDivElement | null>(null);
  const pathname = usePathname();

  const isContactGroupActive = contactSubItems.some((item) =>
    isActive(pathname, item.href)
  );

  useEffect(() => {
    function handleOutsideClick(event: MouseEvent) {
      if (
        dropdownRef.current &&
        !dropdownRef.current.contains(event.target as Node)
      ) {
        setContactMenuOpen(false);
      }
    }
    function handleKeyDown(event: KeyboardEvent) {
      if (event.key === "Escape") {
        setContactMenuOpen(false);
      }
    }
    document.addEventListener("mousedown", handleOutsideClick);
    document.addEventListener("keydown", handleKeyDown);
    return () => {
      document.removeEventListener("mousedown", handleOutsideClick);
      document.removeEventListener("keydown", handleKeyDown);
    };
  }, []);

  return (
    <header className="sticky top-0 z-50 bg-white/80 backdrop-blur-md border-b border-slate-200 shadow-sm">
      <div className="container mx-auto px-6 py-4 flex justify-between items-center gap-4">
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
          className="hidden md:flex space-x-6 items-center font-medium text-slate-700"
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
                    ? "text-primary font-semibold whitespace-nowrap"
                    : "hover:text-accent transition-colors whitespace-nowrap"
                }
              >
                {item.label}
              </Link>
            );
          })}

          {/* Contact dropdown housing Contact Us, Privacy Policy & Terms */}
          <div
            ref={dropdownRef}
            className="relative"
            onMouseEnter={() => setContactMenuOpen(true)}
            onMouseLeave={() => setContactMenuOpen(false)}
          >
            <button
              type="button"
              onClick={() => setContactMenuOpen((open) => !open)}
              aria-expanded={contactMenuOpen}
              aria-haspopup="menu"
              className={`inline-flex items-center gap-1 whitespace-nowrap transition-colors ${
                isContactGroupActive
                  ? "text-primary font-semibold"
                  : "hover:text-accent"
              }`}
            >
              <span>Contact</span>
              <svg
                className={`w-4 h-4 transition-transform ${
                  contactMenuOpen ? "rotate-180" : ""
                }`}
                fill="none"
                stroke="currentColor"
                viewBox="0 0 24 24"
                aria-hidden="true"
              >
                <path
                  strokeLinecap="round"
                  strokeLinejoin="round"
                  strokeWidth={2}
                  d="M19 9l-7 7-7-7"
                />
              </svg>
            </button>

            {contactMenuOpen && (
              <div
                role="menu"
                aria-label="Contact and legal links"
                className="absolute right-0 mt-2 w-64 rounded-xl bg-white border border-slate-200 shadow-xl py-2 z-50"
              >
                {contactSubItems.map((sub) => {
                  const subActive = isActive(pathname, sub.href);
                  return (
                    <Link
                      key={sub.href}
                      href={sub.href}
                      role="menuitem"
                      onClick={() => setContactMenuOpen(false)}
                      aria-current={subActive ? "page" : undefined}
                      className={`block px-4 py-2.5 transition-colors ${
                        subActive
                          ? "bg-blue-50 text-primary"
                          : "hover:bg-slate-50 text-slate-700"
                      }`}
                    >
                      <span className="block text-sm font-semibold">
                        {sub.label}
                      </span>
                      <span className="block text-xs text-slate-500 mt-0.5">
                        {sub.desc}
                      </span>
                    </Link>
                  );
                })}
              </div>
            )}
          </div>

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
            className="btn-primary px-4 py-2 text-sm rounded-lg shadow-none hover:shadow-md inline-flex items-center gap-2 whitespace-nowrap"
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

          {/* Mobile Contact expandable section containing Privacy Policy & Terms */}
          <div className="flex flex-col">
            <button
              type="button"
              onClick={() => setMobileContactOpen((open) => !open)}
              aria-expanded={mobileContactOpen}
              className={`flex items-center justify-between text-left ${
                isContactGroupActive ? "text-primary font-semibold" : "hover:text-accent"
              }`}
            >
              <span>Contact</span>
              <svg
                className={`w-4 h-4 transition-transform ${
                  mobileContactOpen ? "rotate-180" : ""
                }`}
                fill="none"
                stroke="currentColor"
                viewBox="0 0 24 24"
                aria-hidden="true"
              >
                <path
                  strokeLinecap="round"
                  strokeLinejoin="round"
                  strokeWidth={2}
                  d="M19 9l-7 7-7-7"
                />
              </svg>
            </button>
            {mobileContactOpen && (
              <div className="mt-2 ml-3 pl-3 border-l-2 border-slate-200 flex flex-col space-y-2.5 text-sm">
                {contactSubItems.map((sub) => {
                  const subActive = isActive(pathname, sub.href);
                  return (
                    <Link
                      key={sub.href}
                      href={sub.href}
                      onClick={() => {
                        setIsOpen(false);
                        setMobileContactOpen(false);
                      }}
                      aria-current={subActive ? "page" : undefined}
                      className={subActive ? "text-primary font-semibold" : "text-slate-600 hover:text-accent"}
                    >
                      {sub.label}
                    </Link>
                  );
                })}
              </div>
            )}
          </div>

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
