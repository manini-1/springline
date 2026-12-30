// The five agents, each with its letter and its colours. `color` follows light and dark,
// `onDark` is for the sections that are always dark.
export const agents = [
  { name: 'Codex', letter: 'C', color: 'var(--codex)', ink: '#fff', onDark: '#5093ee', inkOnDark: '#fff' },
  {
    name: 'Claude Code',
    letter: 'C',
    color: 'var(--claude)',
    ink: '#fff',
    onDark: '#ce7352',
    inkOnDark: '#fff',
  },
  {
    name: 'OpenCode',
    letter: 'O',
    color: 'var(--opencode)',
    ink: '#fff',
    onDark: '#4a9f8e',
    inkOnDark: '#fff',
  },
  {
    name: 'Antigravity',
    letter: 'A',
    color: 'var(--antigravity)',
    ink: '#000',
    onDark: '#ca9e44',
    inkOnDark: '#000',
  },
  {
    name: 'ZCode',
    letter: 'Z',
    color: 'var(--zcode)',
    ink: 'light-dark(#fff,#000)',
    onDark: '#eaa5d5',
    inkOnDark: '#000',
  },
]
