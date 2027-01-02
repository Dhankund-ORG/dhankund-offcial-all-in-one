import Link from "next/link";
import Image from "next/image";

const playStoreUrl =
  "https://play.google.com/store/apps/details?id=com.dhankund.banker";

export default function Footer() {
  return (
    <footer className="bg-slate-900 text-slate-300 py-12 mt-auto">
      <div className="container mx-auto px-6 grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-8">
        <div>
          <Link href="/" className="text-white flex items-center gap-3 mb-4">
            <Image
              src="/images/dhankund-logo-96.png"
              alt="Dhankund Global Private Limited logo"
              width={44}
              height={44}
              className="w-11 h-11 object-contain rounded-full bg-white/10 p-0.5 shadow-sm flex-shrink-0"
              loading="lazy"
              unoptimized
            />
            <span className="flex flex-col leading-snug">
              <span className="text-base font-extrabold tracking-tight text-white">
                Dhankund Global Private Limited
              </span>
              <span className="text-xs font-semibold text-blue-300 tracking-wide">
                Dhankund Loan Service
              </span>
            </span>
          </Link>
          <p className="text-slate-400 mb-6 text-sm leading-relaxed">
            India&apos;s progressive corporate DSA firm connecting DSAs, bankers, builders, and borrowers with government banks, private banks, and NBFCs nationwide.
          </p>
          <p className="text-slate-500 text-xs">
            &copy; {new Date().getFullYear()} Dhankund Global Private Limited &bull; Dhankund Loan Service. All rights reserved.
          </p>
        </div>
        
        <div>
          <h4 className="text-white font-semibold mb-4">Quick Links</h4>
          <ul className="space-y-2 text-sm">
            <li><Link href="/" className="hover:text-white transition-colors">Home</Link></li>
            <li><Link href="/locations" className="hover:text-white transition-colors font-semibold text-amber-300">Loan Locations (21 States &amp; 189 Cities)</Link></li>
            <li><Link href="/blog" className="hover:text-white transition-colors">Blog</Link></li>
            <li><Link href="/about" className="hover:text-white transition-colors">About Us</Link></li>
            <li><Link href="/career" className="hover:text-white transition-colors">Career</Link></li>
            <li><Link href="/work-from-home" className="hover:text-white transition-colors font-semibold text-emerald-300">Work From Home Job &amp; Partner</Link></li>
            <li><Link href="/partner" className="hover:text-white transition-colors">Partner Login (DSA / Banker / Connector)</Link></li>
            <li><Link href="/contact" className="hover:text-white transition-colors">Contact</Link></li>
            <li>
              <a
                href={playStoreUrl}
                target="_blank"
                rel="noopener noreferrer"
                className="hover:text-white transition-colors"
              >
                Dhankund Banker App
              </a>
            </li>
          </ul>
        </div>
        
        <div>
          <h4 className="text-white font-semibold mb-4">Legal</h4>
          <ul className="space-y-2 text-sm">
            <li><Link href="/privacy" className="hover:text-white transition-colors">Privacy Policy</Link></li>
            <li><Link href="/terms" className="hover:text-white transition-colors">Terms & Conditions</Link></li>
          </ul>
        </div>

        <div>
          <h4 className="text-white font-semibold mb-4">Contact Info</h4>
          <div className="space-y-3 text-sm text-slate-400">
            <div>
              <span className="text-slate-200 block font-medium">Office:</span>
              <p className="leading-snug">LG Floor, Glass Cabin No. 2, Orbit Mall, Vijaynagar, AB Road, Indore 452010</p>
            </div>
            <div>
              <span className="text-slate-200 block font-medium">Phone:</span>
              <p><a href="tel:+919669084666" className="hover:text-white transition-colors">+91 96690 84666</a></p>
              <p><a href="tel:+916268147177" className="hover:text-white transition-colors">+91 62681 47177</a></p>
            </div>
            <div>
              <span className="text-slate-200 block font-medium">Email:</span>
              <p><a href="mailto:info@dhankund.com" className="hover:text-white transition-colors">info@dhankund.com</a></p>
            </div>
          </div>
        </div>
      </div>
    </footer>
  );
}
