// The made-up day that all four looks tell, so that they can be compared.

const limit = (name, used, elapsed, resetsIn, runsOut) => ({ name, used, elapsed, resetsIn, runsOut })

// `elapsed` is how much of the limit's time has passed: the mark on the track.
export const sample = [
  {
    name: 'Codex',
    limits: [limit('5-hour', 82, 47, '2 hr 40 min', 'Runs out in 31 min'), limit('Weekly', 27, 31, '5 days')],
    tightest: { left: 18, even: 53, name: '5-hour', wait: '30 min', runsOut: true },
  },
  {
    name: 'Claude',
    limits: [limit('5-hour', 38, 67, '1 hr 40 min'), limit('Weekly', 61, 75, '1 day 19 hr')],
    tightest: { left: 39, even: 25, name: 'weekly', wait: '2 days' },
  },
  {
    name: 'OpenCode Go',
    limits: [
      limit('5-hour', 12, 25, '3 hr 45 min'),
      limit('Weekly', 30, 36, '4 days'),
      limit('Monthly', 41, 57, '13 days'),
    ],
    tightest: { left: 59, even: 43, name: 'monthly', wait: '13 days' },
  },
  {
    name: 'Antigravity',
    limits: [
      limit('Gemini 5-hour', 24, 33, '3 hr 20 min'),
      limit('Gemini weekly', 35, 47, '4 days'),
      limit('Claude/GPT 5-hour', 15, 17, '4 hr 10 min'),
      limit('Claude/GPT weekly', 41, 47, '4 days'),
    ],
    tightest: { left: 59, even: 53, name: 'weekly', wait: '4 days' },
  },
  {
    name: 'ZCode',
    limits: [limit('5-hour', 34, 50, '2 hr 30 min'), limit('Web tools monthly', 9, 73, '8 days')],
    tightest: { left: 66, even: 50, name: '5-hour', wait: '3 hr' },
  },
]

export const headline = 'Codex runs out in about 30 minutes, two hours before it resets.'
export const shortHeadline = 'Codex runs out in about 30 minutes.'
