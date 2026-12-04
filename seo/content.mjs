// Text of the information pages. Keep in step with lib/web/web_pages.dart.

export const FREE_LISTING_LIMIT = 4;
export const SUPPORT_EMAIL = 'kuseli13@gmail.com';

export const INFO = {
  about: {
    path: '/about',
    title: 'How UNI-SHOP works | UNI-SHOP',
    h1: 'How UNI-SHOP works',
    description: 'UNI-SHOP connects students in Malawi who want to buy and sell products and services on and around their campus.',
    blocks: [
      ['Find what you need', 'Browse products and services posted by students, filter by category and campus, and save listings you like.'],
      ['Talk to the seller', 'Message the seller inside UNI-SHOP or chat on WhatsApp. Agree the price, the place and the time yourselves.'],
      ['Sell your own things', 'Create a seller account, post a listing with photos and a price, and answer messages from interested students.'],
      ['Pay each other directly', 'UNI-SHOP does not handle payments between students. You pay and get paid outside the app, in person.'],
      ['Verified sellers', 'Sellers can verify their identity and get a verified badge so buyers know who they are dealing with.'],
    ],
  },
  help: {
    path: '/help',
    title: 'Help and FAQ | UNI-SHOP',
    h1: 'Help and FAQ',
    description: 'Quick answers to the questions students ask most about buying and selling on UNI-SHOP.',
    blocks: [
      ['Is UNI-SHOP free?', `Yes. Buying is free. Sellers can keep ${FREE_LISTING_LIMIT} live listings for free and can subscribe to post more.`],
      ['How do I pay for an item?', 'You pay the seller directly when you meet. UNI-SHOP does not take or hold the money for a deal.'],
      ['How do I contact a seller?', 'Open a listing and choose Message seller, or Chat on WhatsApp. You need an account to send messages.'],
      ['How do I become a seller?', 'Use Post listing in the top bar, then finish the short seller setup. Verification is optional but recommended.'],
      ['How do I report a problem?', 'Use the flag button on a listing or a profile. Our team reviews every report.'],
      ['I forgot my password', 'On the sign in page choose Forgot password and follow the steps. A code is sent to your email.'],
    ],
    faq: true,
  },
  safety: {
    path: '/safety',
    title: 'Safety guidelines | UNI-SHOP',
    h1: 'Safety guidelines',
    description: 'Simple habits that keep every student deal safe: meet in public, check before you pay and never pay in advance.',
    blocks: [
      ['Meet in public', 'Meet on campus in a busy, well lit place such as the library, a cafeteria or a student centre.'],
      ['Check before you pay', 'Look at the item or confirm the service first. Pay only when you are happy with what you receive.'],
      ['Never pay in advance', 'Do not send money for something you have not seen, even if the seller promises to deliver later.'],
      ['Bring a friend', 'For larger purchases, go with someone you trust and tell a friend where you are going.'],
      ['Protect your details', 'Keep your passwords and codes private. UNI-SHOP staff will never ask for them.'],
      ['Report anything suspicious', 'Use the report button on a listing or profile. Blocking a person stops them from messaging you.'],
    ],
  },
  contact: {
    path: '/contact',
    title: 'Contact us | UNI-SHOP',
    h1: 'Contact us',
    description: 'Questions, problems or ideas? Email the UNI-SHOP team. We usually reply within two working days.',
    blocks: [
      ['Email', SUPPORT_EMAIL],
      ['Response time', 'We usually reply within two working days.'],
      ['Before you write', 'Please include your name, the email you signed up with and a short description of what happened.'],
    ],
  },
  terms: {
    path: '/terms',
    title: 'Terms of Service | UNI-SHOP',
    h1: 'Terms of Service',
    description: 'The rules for using UNI-SHOP, the student marketplace for Malawian colleges and universities.',
    blocks: [],
  },
  privacy: {
    path: '/privacy',
    title: 'Privacy Policy | UNI-SHOP',
    h1: 'Privacy Policy',
    description: 'How UNI-SHOP collects, uses and protects your information.',
    blocks: [],
  },
  sellers: {
    path: '/sellers',
    title: 'Student sellers in Malawi | UNI-SHOP',
    h1: 'Sellers',
    description: 'Meet the students selling products and services on UNI-SHOP. Check ratings and verified badges before you buy.',
    blocks: [],
  },
};
