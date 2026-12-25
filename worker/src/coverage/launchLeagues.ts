export interface LaunchLeague {
  code: string;
  tier: string;
  countries: string[];
  /** Possible provider names, best first. Matching ignores case, accents and punctuation. */
  names: string[];
  expectsXg: boolean;
}

/** The 30 launch leagues from docs/02-game-design.md 2.5. IDs are always looked up, never typed. */
export const launchLeagues: readonly LaunchLeague[] = [
  { code: 'ENG1', tier: 'A', countries: ['England'], names: ['Premier League'], expectsXg: true },
  { code: 'ESP1', tier: 'A', countries: ['Spain'], names: ['La Liga'], expectsXg: true },
  { code: 'ITA1', tier: 'A', countries: ['Italy'], names: ['Serie A'], expectsXg: true },
  { code: 'GER1', tier: 'A', countries: ['Germany'], names: ['Bundesliga'], expectsXg: true },
  { code: 'FRA1', tier: 'A', countries: ['France'], names: ['Ligue 1'], expectsXg: true },
  {
    code: 'POR1',
    tier: 'B',
    countries: ['Portugal'],
    names: ['Liga Portugal', 'Primeira Liga'],
    expectsXg: true,
  },
  { code: 'ENG2', tier: 'B', countries: ['England'], names: ['Championship'], expectsXg: true },
  {
    code: 'BRA1',
    tier: 'B',
    countries: ['Brazil'],
    names: ['Serie A', 'Brasileirao'],
    expectsXg: true,
  },
  {
    code: 'BEL1',
    tier: 'B',
    countries: ['Belgium'],
    names: ['Pro League', 'First Division A', 'Jupiler Pro League'],
    expectsXg: true,
  },
  { code: 'NED1', tier: 'B', countries: ['Netherlands'], names: ['Eredivisie'], expectsXg: true },
  {
    code: 'ARG1',
    tier: 'B',
    countries: ['Argentina'],
    names: ['Liga Profesional', 'Liga Profesional de Futbol', 'Superliga'],
    expectsXg: true,
  },
  {
    code: 'USA1',
    tier: 'B',
    countries: ['United States', 'USA'],
    names: ['Major League Soccer', 'MLS'],
    expectsXg: true,
  },
  { code: 'MEX1', tier: 'B', countries: ['Mexico'], names: ['Liga MX'], expectsXg: true },
  {
    code: 'DEN1',
    tier: 'C',
    countries: ['Denmark'],
    names: ['Superliga', 'Superligaen'],
    expectsXg: true,
  },
  {
    code: 'JPN1',
    tier: 'C',
    countries: ['Japan'],
    names: ['J1 League', 'J League', 'J-League'],
    expectsXg: true,
  },
  { code: 'GER2', tier: 'C', countries: ['Germany'], names: ['2. Bundesliga'], expectsXg: true },
  {
    code: 'TUR1',
    tier: 'C',
    countries: ['Turkey', 'Türkiye', 'Turkiye'],
    names: ['Super Lig'],
    expectsXg: true,
  },
  { code: 'POL1', tier: 'C', countries: ['Poland'], names: ['Ekstraklasa'], expectsXg: true },
  { code: 'SUI1', tier: 'C', countries: ['Switzerland'], names: ['Super League'], expectsXg: true },
  {
    code: 'AUT1',
    tier: 'C',
    countries: ['Austria'],
    names: ['Bundesliga', 'Admiral Bundesliga'],
    expectsXg: true,
  },
  { code: 'SWE1', tier: 'C', countries: ['Sweden'], names: ['Allsvenskan'], expectsXg: true },
  { code: 'NOR1', tier: 'C', countries: ['Norway'], names: ['Eliteserien'], expectsXg: true },
  {
    code: 'GRE1',
    tier: 'C',
    countries: ['Greece'],
    names: ['Super League', 'Super League 1'],
    expectsXg: true,
  },
  { code: 'SCO1', tier: 'C', countries: ['Scotland'], names: ['Premiership'], expectsXg: true },
  {
    code: 'KOR1',
    tier: 'D',
    countries: ['South Korea', 'Korea Republic', 'Korea South'],
    names: ['K League 1', 'K-League 1'],
    expectsXg: false,
  },
  {
    code: 'KSA1',
    tier: 'D',
    countries: ['Saudi Arabia'],
    names: ['Pro League', 'Saudi Pro League', 'Professional League'],
    expectsXg: true,
  },
  {
    code: 'COL1',
    tier: 'D',
    countries: ['Colombia'],
    names: ['Primera A', 'Liga BetPlay'],
    expectsXg: false,
  },
  {
    code: 'AUS1',
    tier: 'D',
    countries: ['Australia'],
    names: ['A-League Men', 'A-League'],
    expectsXg: true,
  },
  { code: 'EGY1', tier: 'E', countries: ['Egypt'], names: ['Premier League'], expectsXg: false },
  {
    code: 'RSA1',
    tier: 'E',
    countries: ['South Africa'],
    names: ['Premiership', 'Premier Soccer League', 'Premier League'],
    expectsXg: false,
  },
];
