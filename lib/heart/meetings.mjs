import { STUDIES } from './studies-data.mjs';

// Where the society lists the late-breaking studies.
const PROGRAMS = {
  'sts-2027': 'https://www.sts.org/sites/default/files/2026-12/STS_2027_Final_Program_v3.pdf',
  'tct-2026': 'https://tctconference.com/late-breaking-clinical-trials-science',
  'aha-2026': 'https://professional.heart.org/en/meetings/scientific-sessions/programming/late-breaking-science',
  'esc-2026': 'https://esc365.escardio.org/esc-congress/programme',
};

// The meetings shown in the app. Every date was read on the society's own page on the day in `checked`.
// To change one, edit it here with its new `checked` day; the app picks it up from the feed.
const meeting = (id, name, full, start, end, city, side, url, deadlines = [], note = null, checked = '2026-12-30') =>
  ({ id: `${id}-${start.slice(0, 4)}`, name, full, start, end, city, side, url, checked, note,
    deadlines: deadlines.map(([label, date, kind]) => ({ label, date, kind: kind === 'r' ? 'registration' : 'submission' })),
    program: PROGRAMS[`${id}-${start.slice(0, 4)}`] || null,
    studies: STUDIES[`${id}-${start.slice(0, 4)}`]?.map(([study, trial, title, at, words, doi, author]) =>
      ({ id: `${id}-${start.slice(0, 4)}/${study}`, trial, title, day: at.slice(0, 10), at: new Date(at).toISOString().replace('.000Z', 'Z'), words, doi, author })) });

export const MEETINGS = [
  // Over. Kept for their late-breaking research.
  meeting('esc', 'ESC Congress', 'European Society of Cardiology', '2026-08-28', '2026-08-31', 'Munich', 'cardiology', 'https://escardio.org/events/congresses/esc-congress'),
  meeting('tct', 'TCT', 'Transcatheter Cardiovascular Therapeutics', '2026-10-31', '2026-11-03', 'San Diego', 'cardiology', 'https://tctconference.com/'),
  meeting('aha', 'AHA', 'American Heart Association Scientific Sessions', '2026-11-06', '2026-11-09', 'Chicago', 'cardiology', 'https://professional.heart.org/en/meetings/scientific-sessions'),
  meeting('sts', 'STS', 'Society of Thoracic Surgeons', '2027-01-28', '2027-01-31', 'San Diego', 'surgery', 'https://sts.org/annual-meeting-faq',
    [['Last day to cancel for a refund', '2027-01-12', 'r']], 'Submissions are closed.'),
  meeting('crt', 'CRT', 'Cardiovascular Research Technologies', '2027-03-06', '2027-03-09', 'Washington, DC', 'cardiology', 'https://crtmeeting.org/',
    [['Innovation submissions close', '2027-01-08', 'a'], ['Late-breaking trials close', '2027-01-15', 'a'], ['Advance rate ends', '2027-02-05', 'r']], 'Abstracts are closed.'),
  meeting('acc', 'ACC', 'American College of Cardiology, with the World Congress of Cardiology', '2027-04-10', '2027-04-12', 'Houston', 'cardiology',
    'https://accscientificsession.acc.org/Registration-and-Hotels/Registration-Rates-and-Dates', [['Advance rate ends', '2027-02-24', 'r']], 'Late-breaking trial submissions are closed.'),
  meeting('ishlt', 'ISHLT', 'International Society for Heart and Lung Transplantation', '2027-04-14', '2027-04-17', 'Sydney', 'both', 'https://ishlt.org/annual-meeting/registration',
    [['Early rate ends', '2027-02-03', 'r']], 'Abstracts are closed.'),
  meeting('aats', 'AATS', 'American Association for Thoracic Surgery', '2027-05-01', '2027-05-04', 'Los Angeles', 'surgery', 'https://events.aats.org/am27/frequently-asked-questions-am27',
    [['Early rate ends', '2027-02-16', 'r'], ['Advance rate ends', '2027-03-30', 'r']], 'Submissions are closed.'),
  meeting('scai', 'SCAI', 'Society for Cardiovascular Angiography and Interventions', '2027-05-02', '2027-05-04', 'Fort Lauderdale', 'cardiology', 'https://scai.org/scai2027',
    [['Abstracts and cases close', '2027-01-12', 'a']]),
  meeting('hrs', 'Heart Rhythm', 'Heart Rhythm Society', '2027-05-13', '2027-05-16', 'San Francisco', 'cardiology', 'https://heartrhythm.com/registration',
    [['Early rate ends', '2027-02-11', 'r'], ['Late-breaking trials close', '2027-02-16', 'a']], 'Late-breaking submissions open January 11.'),
  meeting('europcr', 'EuroPCR', 'Interventional cardiology', '2027-05-18', '2027-05-21', 'Paris', 'cardiology', 'https://pcronline.com/Courses/EuroPCR/call-for-submissions/Call-for-Science',
    [['Abstracts close', '2027-01-11', 'a'], ['Late-breaking trials close', '2027-01-25', 'a'], ['Early rate ends', '2027-02-10', 'r']]),
  meeting('nyvalves', 'New York Valves', 'The Structural Heart Summit', '2027-06-23', '2027-06-25', 'New York', 'both', 'https://crf.org/crf/news-and-events/events-calendar'),
  meeting('esc', 'ESC Congress', 'European Society of Cardiology', '2027-08-27', '2027-08-30', 'Milan', 'cardiology', 'https://escardio.org/events/congresses/esc-congress',
    [['Abstracts close', '2027-03-01', 'a'], ['Early rate ends', '2027-05-31', 'r']]),
  meeting('hfsa', 'HFSA', 'Heart Failure Society of America', '2027-09-24', '2027-09-27', 'Charlotte', 'both', 'https://hfsa.org/hfsa-annual-scientific-meeting-2027'),
  meeting('elso', 'ELSO', 'Extracorporeal Life Support Organization', '2027-09-25', '2027-09-28', 'Denver', 'both', 'https://elso.org'),
  meeting('eacts', 'EACTS', 'European Association for Cardio-Thoracic Surgery', '2027-10-06', '2027-10-09', 'Berlin', 'surgery', 'https://www.eacts.org/41st-eacts-annual-meeting/'),
  meeting('tct', 'TCT', 'Transcatheter Cardiovascular Therapeutics', '2027-10-18', '2027-10-21', 'San Francisco', 'cardiology', 'https://crf.org/crf/news-and-events/events-calendar'),
  meeting('aha', 'AHA', 'American Heart Association Scientific Sessions', '2027-11-05', '2027-11-08', 'Boston', 'cardiology', 'https://professional.heart.org/en/meetings/scientific-sessions',
    [['Session ideas close', '2027-01-04', 'a']], 'Abstract dates are not posted yet.'),
  meeting('mitral', 'Mitral Conclave', 'American Association for Thoracic Surgery', '2027-12-16', '2027-12-17', 'New York', 'both', 'https://aats.org/all-future-meetings'),
];

// Still to come, or over for less than a week. With late-breaking research, about eleven months, until the next edition is near.
export const meetingsFrom = (now) => MEETINGS.filter((m) => Date.parse(m.end) > now - (m.studies ? 330 : 7) * 86400000);
