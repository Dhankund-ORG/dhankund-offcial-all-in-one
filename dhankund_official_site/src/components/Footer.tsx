import Link from "next/link";
import Image from "next/image";

const playStoreUrl =
  "https://play.google.com/store/apps/details?id=com.dhankund.banker";

export default function Footer() {
  return (
    <footer className="bg-slate-900 text-slate-300 py-12 mt-auto">
      <div className="container mx-auto px-6 grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-8">
        <div>
          <Link href="/" className="text-2xl font-extrabold text-white flex items-center gap-2.5 mb-4">
            <Image
              src="/images/dhankund-logo-96.png"
              alt="Dhankund logo"
              width={36}
              height={36}
              className="w-9 h-9 object-contain rounded-full bg-white/10 p-0.5 shadow-sm"
              loading="lazy"
              unoptimized
            />
            <span className="tracking-tight">Dhankund Global</span>
          </Link>
          <p className="text-slate-400 mb-6 text-sm leading-relaxed">
            Empowering your financial journey. Dhankund provides comprehensive loan solutions and business consulting services across India.
          </p>
          <p className="text-slate-500 text-xs">
            &copy; {new Date().getFullYear()} Dhankund Global Private Limited. All rights reserved.
          </p>
        </div>
        
        <div>
          <h4 className="text-white font-semibold mb-4">Quick Links</h4>
          <ul className="space-y-2 text-sm">
            <li><Link href="/" className="hover:text-white transition-colors">Home</Link></li>
            <li><Link href="/blog" className="hover:text-white transition-colors">Blog</Link></li>
            <li><Link href="/about" className="hover:text-white transition-colors">About Us</Link></li>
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
