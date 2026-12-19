// Runs the issue check exactly as reusable-pr-checks.yml defines it: the
// `run` script of its "Match PR to an open issue" step, with a fake `gh` on
// PATH that answers from FIXTURES.
import { afterAll, describe, expect, test } from "bun:test";
import { chmodSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

type Step = { name?: string; run?: string };
type Workflow = { jobs: Record<string, { steps?: Step[] }> };

const workflow = Bun.YAML.parse(
    await Bun.file(
        new URL("../.github/workflows/reusable-pr-checks.yml", import.meta.url),
    ).text(),
) as Workflow;
const script = workflow.jobs.issue?.steps?.find(
    (step) => step.name === "Match PR to an open issue",
)?.run;
if (!script) throw new Error("issue step not found in reusable-pr-checks.yml");

const dir = mkdtempSync(join(tmpdir(), "check-issue-"));
const scriptPath = join(dir, "check.sh");
writeFileSync(scriptPath, script);
// Fake gh: `gh api repos/<repo>/issues/<n>` prints FIXTURES[n], or fails
// like gh does on a 404. Every call is logged so tests can see the order.
writeFileSync(
    join(dir, "gh"),
    `#!/usr/bin/env bash
n="\${2##*/}"
echo "$n" >>"$GH_LOG"
body=$(jq -c --arg n "$n" '.[$n] // empty' <<<"$FIXTURES")
if [ -z "$body" ]; then echo "gh: Not Found (HTTP 404)" >&2; exit 1; fi
echo "$body"
`,
);
chmodSync(join(dir, "gh"), 0o755);
afterAll(() => rmSync(dir, { recursive: true, force: true }));

type Issue = {
    title?: string;
    state?: string;
    pull_request?: unknown;
};

let runCount = 0;
async function check(opts: {
    title?: string;
    body?: string;
    branch?: string;
    issues?: Record<number, Issue>;
}) {
    const log = join(dir, `calls-${runCount}`);
    const summary = join(dir, `summary-${runCount++}`);
    writeFileSync(log, "");
    const fixtures = Object.fromEntries(
        Object.entries(opts.issues ?? {}).map(([n, issue]) => [
            n,
            {
                number: Number(n),
                title: "An issue",
                state: "open",
                html_url: `https://github.com/o/r/issues/${n}`,
                ...issue,
            },
        ]),
    );
    // The shell GitHub uses for `run` steps on Linux.
    const proc = Bun.spawn(
        ["bash", "--noprofile", "--norc", "-eo", "pipefail", scriptPath],
        {
            env: {
                PATH: `${dir}:${process.env.PATH}`,
                PR_TITLE: opts.title ?? "A change",
                PR_BODY: opts.body ?? "",
                HEAD_REF: opts.branch ?? "feat/no-number",
                GITHUB_REPOSITORY: "o/r",
                GITHUB_STEP_SUMMARY: summary,
                FIXTURES: JSON.stringify(fixtures),
                GH_LOG: log,
            },
            stdout: "pipe",
            stderr: "pipe",
        },
    );
    const out = await new Response(proc.stdout).text();
    const code = await proc.exited;
    const calls = (await Bun.file(log).text()).split("\n").filter(Boolean);
    const summaryText = (await Bun.file(summary).exists())
        ? await Bun.file(summary).text()
        : "";
    return { code, out, calls: calls.map(Number), summary: summaryText };
}

describe("finding issue numbers", () => {
    test("a number in the PR title", async () => {
        const r = await check({
            title: "#12: Add JWT auth",
            issues: { 12: {} },
        });
        expect(r.code).toBe(0);
        expect(r.calls).toEqual([12]);
    });

    test("Closes #N in the PR body", async () => {
        const r = await check({
            body: "Some text\n\nCloses #34",
            issues: { 34: {} },
        });
        expect(r.code).toBe(0);
        expect(r.calls).toEqual([34]);
    });

    test("falls back to the branch name", async () => {
        const r = await check({ branch: "feat/12-jwt", issues: { 12: {} } });
        expect(r.code).toBe(0);
        expect(r.calls).toEqual([12]);
    });

    test("fails when there is no reference", async () => {
        const r = await check({ branch: "feat/jwt-auth" });
        expect(r.code).toBe(1);
        expect(r.out).toContain("No issue reference found");
        expect(r.calls).toEqual([]);
    });

    test("tries closing keywords first, even after other mentions", async () => {
        const r = await check({
            body: "Stacked on #12 (Docker).\n\nCloses #13",
        });
        expect(r.calls).toEqual([13, 12]);
        const r2 = await check({
            title: "See #1",
            body: "fixes #2, Resolved #3",
        });
        expect(r2.calls).toEqual([2, 3, 1]);
    });

    test("title and body mentions before the branch, without duplicates", async () => {
        const r = await check({
            title: "#5 and #6",
            body: "Closes #6",
            branch: "feat/7-x",
        });
        expect(r.calls).toEqual([6, 5, 7]);
        const r2 = await check({ title: "Closes #7", branch: "feat/7-x" });
        expect(r2.calls).toEqual([7]);
    });
});

describe("judging each issue", () => {
    test("accepts an open issue and writes the summary", async () => {
        const r = await check({
            title: "#12",
            issues: { 12: { title: "JWT auth" } },
        });
        expect(r.code).toBe(0);
        expect(r.summary).toBe(
            "**Issue:** [#12](https://github.com/o/r/issues/12): JWT auth\n",
        );
    });

    test("rejects a closed issue", async () => {
        const r = await check({
            title: "#12",
            issues: { 12: { state: "closed" } },
        });
        expect(r.code).toBe(1);
        expect(r.out).toContain("Issue #12 is closed");
    });

    test("rejects a pull request number", async () => {
        const r = await check({
            title: "#12",
            issues: { 12: { pull_request: {} } },
        });
        expect(r.code).toBe(1);
        expect(r.out).toContain("#12 is a pull request");
    });

    test("reports a number that doesn't exist", async () => {
        const r = await check({ title: "#99" });
        expect(r.code).toBe(1);
        expect(r.out).toContain("Issue #99 does not exist");
    });

    test("skips a pull request and accepts the next open issue", async () => {
        const r = await check({
            body: "Stacked on #12.\n\nCloses #13",
            issues: { 13: { pull_request: {} }, 12: {} },
        });
        expect(r.code).toBe(0);
        expect(r.calls).toEqual([13, 12]);
    });
});

describe("the summary line", () => {
    test("neutralises images and links in an issue title", async () => {
        const r = await check({
            title: "#12",
            issues: { 12: { title: "![x](https://evil/p)" } },
        });
        expect(r.summary).toContain(": \\!\\[x\\]\\(https://evil/p\\)\n");
    });

    test("leaves plain words alone", async () => {
        const r = await check({
            title: "#12",
            issues: { 12: { title: "Add JWT auth" } },
        });
        expect(r.summary).toContain(": Add JWT auth\n");
    });
});
