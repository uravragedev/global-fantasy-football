import { pageSchema } from './schema.ts';

const BASE_URL = 'https://api.sportmonks.com/v3/football';
const MAX_ATTEMPTS = 4;

export class ProviderError extends Error {}

type Fetch = (url: string, init: { headers: Record<string, string> }) => Promise<Response>;

export interface ClientOptions {
  token: string;
  fetch?: Fetch;
  sleep?: (ms: number) => Promise<void>;
}

/** Small read-only client. The token goes in a header so it never appears in a URL or log. */
export class CoverageClient {
  calls = 0;
  readonly #token: string;
  readonly #fetch: Fetch;
  readonly #sleep: (ms: number) => Promise<void>;

  constructor({ token, fetch: fetchImpl, sleep }: ClientOptions) {
    this.#token = token;
    this.#fetch = fetchImpl ?? ((url, init) => fetch(url, init));
    this.#sleep = sleep ?? ((ms) => new Promise((resolve) => setTimeout(resolve, ms)));
  }

  async getPage(path: string, params: Record<string, string>) {
    const url = `${BASE_URL}${path}?${new URLSearchParams(params)}`;
    for (let attempt = 1; ; attempt++) {
      this.calls++;
      const response = await this.#fetch(url, { headers: { Authorization: this.#token } });
      if (response.ok) return pageSchema.parse(await response.json());
      const retryable = response.status === 429 || response.status >= 500;
      if (!retryable || attempt === MAX_ATTEMPTS) {
        const body = (await response.text()).slice(0, 200);
        throw new ProviderError(`${path} returned ${response.status}: ${body}`);
      }
      await this.#sleep(1000 * 2 ** attempt);
    }
  }

  async getAll(path: string, params: Record<string, string>): Promise<unknown[]> {
    const items: unknown[] = [];
    for (let page = 1; ; page++) {
      const result = await this.getPage(path, { ...params, per_page: '50', page: String(page) });
      items.push(...result.data);
      if (result.pagination?.has_more !== true) return items;
    }
  }
}
