// Runs the "Report findings" step exactly as reusable-static-analysis.yml
// defines it, on made-up Semgrep results.
import { afterAll, expect, test } from "bun:test";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

type Step = { name?: string; run?: string };
type Workflow = { jobs: Record<string, { steps?: Step[] }> };

const workflow = Bun.YAML.parse(
    await Bun.file(
        new URL(
            "../.github/workflows/reusable-static-analysis.yml",
            import.meta.url,
        ),
    ).text(),
) as Workflow;
const script = workflow.jobs.semgrep?.steps?.find(
    (step) => step.name === "Report findings",
)?.run;
if (!script) throw new Error("report step not found");

const dir = mkdtempSync(join(tmpdir(), "semgrep-report-"));
mkdirSync(join(dir, "semgrep"));
afterAll(() => rmSync(dir, { recursive: true, force: true }));

function finding(category: string, confidence?: string, message = "Bad.") {
    return {
        check_id: "semgrep.rules.javascript.some-rule",
        path: "src/a,b.ts",
        start: { line: 7 },
        extra: { message, metadata: { category, confidence } },
    };
}

async function report(results: unknown[]) {
    writeFileSync(
        join(dir, "semgrep/results.json"),
        JSON.stringify({ results, paths: { scanned: ["src/a,b.ts"] } }),
    );
    // How GitHub runs a `run:` step.
    const proc = Bun.spawn(["bash", "-e", "-c", script as string], {
        env: { ...process.env, RUNNER_TEMP: dir },
        stdout: "pipe",
        stderr: "pipe",
    });
    const out = await new Response(proc.stdout).text();
    return { code: await proc.exited, out };
}

test("passes with no findings", async () => {
    const { code, out } = await report([]);
    expect(code).toBe(0);
    expect(out).toContain("Scanned 1 files.");
});

test("ignores low-confidence and non-security findings", async () => {
    const { code } = await report([
        finding("security", "LOW"),
        finding("security"),
        finding("best-practice", "HIGH"),
    ]);
    expect(code).toBe(0);
});

test.each(["MEDIUM", "HIGH"])("fails on a %s security finding", async (c) => {
    const { code, out } = await report([
        finding("security", "LOW"),
        finding("security", c),
    ]);
    expect(code).toBe(1);
    expect(out).toContain(
        "::error file=src/a%2Cb.ts,line=7,title=some-rule::Bad.",
    );
    expect(out).toContain("1 finding(s).");
});

test("keeps a message on one line, so it can't add its own command", async () => {
    const { out } = await report([
        finding("security", "HIGH", "100%\n::warning::injected"),
    ]);
    expect(out).toContain("::100%25%0A::warning::injected");
    expect(out).not.toContain("\n::warning::");
});
