// 後台的詞庫：看每個詞寫了什麼、標在哪裡；改掉不對的解釋，或不再標某個詞。
import { useState } from "react";
import { Form, Link, useSearchParams, type LoaderFunctionArgs } from "react-router";
import { SITE } from "@aihot/site";
import { useAdminAction } from "@aihot/web/features/admin/action";
import { AdminPage, Badge, Button, Card, Empty, Field, FilterChips, Input, Pager, ReasonDialog, Select, Textarea, Time } from "@aihot/web/features/admin/ui";
import { adminGet } from "@aihot/web/lib/admin.server";
import { KINDS, type AdminGlossary, type AdminTerm, type AdminTermUpdate, type Kind } from "../types.ts";

export async function loader({ request }: LoaderFunctionArgs) {
  return adminGet<AdminGlossary>(request, `/api/admin/glossary${new URL(request.url).search}`);
}

export const meta = () => [{ title: `名詞解釋 · ${SITE.name} 後臺` }];

const STATUS: Record<AdminTerm["status"], { label: string; tone: "ok" | "accent" | "muted" | "warn" }> = {
  auto: { label: "自動", tone: "muted" }, edited: { label: "改過", tone: "accent" }, hidden: { label: "不標", tone: "warn" }, unclear: { label: "查無依據", tone: "muted" },
};

function Term({ term }: { term: AdminTerm }) {
  const { run, pending } = useAdminAction();
  const [dialog, setDialog] = useState<null | "edit" | "hide">(null);
  const [draft, setDraft] = useState({ name: term.name, kind: term.kind, gloss: term.gloss, url: term.link?.url ?? "" });
  const hidden = term.status === "hidden";
  const save = async (change: Omit<AdminTermUpdate, "version">, success: string) =>
    (await run("PATCH", `/api/admin/glossary/${term.id}`, { ...change, version: term.updatedAt }, { label: `term-${term.id}`, success })) !== null;
  return (
    <article className="rounded-panel bg-surface p-4 ring-1 ring-line">
      <div className="flex flex-wrap items-center gap-2 text-[12.5px] text-ink-3">
        <h2 className="text-[15px] font-semibold text-ink">{term.name}</h2>
        <Badge tone="info">{KINDS[term.kind]}</Badge>
        {term.status !== "auto" && <Badge tone={STATUS[term.status].tone}>{STATUS[term.status].label}</Badge>}
        <Time at={term.updatedAt} />
        <span className="ml-auto flex gap-1.5">
          <Button size="sm" onClick={() => setDialog("edit")}>修改</Button>
          {term.status !== "unclear" && <Button size="sm" tone="ghost" onClick={() => setDialog("hide")}>{hidden ? "恢復標註" : "不再標註"}</Button>}
        </span>
      </div>
      {term.gloss && <p className="mt-2 text-[14px] leading-relaxed text-ink">{term.gloss}</p>}
      <p className="mt-1.5 text-[12.5px] leading-relaxed text-ink-3">
        {term.link && <><a className="text-accent" href={term.link.url} target="_blank" rel="noreferrer">{term.link.label} {term.link.detail}</a> · </>}
        {term.latest ? <>標在 <span className="num">{term.marks}</span> 篇，最近一篇：<Link className="hover:text-accent" to={`/items/${term.latest.id}`}>{term.latest.title}</Link></> : "沒有標在任何文章"}
      </p>
      <p className="mt-1.5 break-words text-[12px] leading-relaxed text-ink-4">{term.status === "unclear" ? "原因" : "依據"}：{term.evidence}</p>
      <ReasonDialog open={dialog === "edit"} title={`修改「${term.name}」`} description="站上所有提到它的文章會一起變。" confirmLabel="儲存" busy={!!pending} onClose={() => setDialog(null)}
        onSubmit={(reason) => save({ name: draft.name.trim(), kind: draft.kind, gloss: draft.gloss.trim(), url: draft.url.trim() || null, reason }, "已儲存")}>
        <Field label="名稱"><Input value={draft.name} onChange={(e) => setDraft({ ...draft, name: e.target.value })} required maxLength={80} /></Field>
        <Field label="類型">
          <Select value={draft.kind} onChange={(e) => setDraft({ ...draft, kind: e.target.value as Kind })}>
            {Object.entries(KINDS).map(([kind, label]) => <option key={kind} value={kind}>{label}</option>)}
          </Select>
        </Field>
        <Field label="一句解釋"><Textarea value={draft.gloss} onChange={(e) => setDraft({ ...draft, gloss: e.target.value })} required maxLength={200} rows={3} /></Field>
        <Field label="維基百科或官網的網址" hint="留空就不放連結，讀者會看到「上網搜尋」。"><Input type="url" value={draft.url} onChange={(e) => setDraft({ ...draft, url: e.target.value })} /></Field>
      </ReasonDialog>
      <ReasonDialog open={dialog === "hide"} title={hidden ? `恢復標註「${term.name}」` : `不再標註「${term.name}」`} confirmLabel={hidden ? "恢復" : "不再標註"} busy={!!pending}
        description={hidden ? "提到它的文章會重新出現虛線。" : "已經標過的文章也會一起拿掉，之後的文章不再挑它。"} onClose={() => setDialog(null)}
        onSubmit={(reason) => save({ hidden: !hidden, reason }, hidden ? "已恢復" : "已不再標註")} />
    </article>
  );
}

export default function GlossaryAdmin({ loaderData }: { loaderData: AdminGlossary }) {
  const { rows, counts, page, waiting } = loaderData;
  const [sp] = useSearchParams();
  const total = Object.values(counts).reduce((a, b) => a + b, 0);
  return (
    <AdminPage title="名詞解釋" subtitle={`文章裡點一下會跳出解釋的詞，全站共用一份：改一次，所有文章一起變。${waiting ? `還有 ${waiting} 篇文章等著標。` : ""}`}>
      <div className="mb-4 flex flex-col gap-3 lg:flex-row lg:items-start lg:justify-between">
        <FilterChips param="status" options={[{ value: "", label: "全部", count: total }, ...Object.entries(STATUS).map(([value, { label }]) => ({ value, label, count: counts[value as AdminTerm["status"]] }))]} />
        <Form method="get" className="w-full max-w-xs">
          {sp.get("status") && <input type="hidden" name="status" value={sp.get("status")!} />}
          <Input name="q" defaultValue={sp.get("q") ?? ""} placeholder="搜尋名詞或解釋" aria-label="搜尋名詞" />
        </Form>
      </div>
      <div className="space-y-3">
        {rows.length ? rows.map((term) => <Term key={`${term.id}-${term.updatedAt}`} term={term} />) : <Card><Empty>沒有符合條件的名詞</Empty></Card>}
      </div>
      <Pager page={page} hasMore={rows.length === 50} />
    </AdminPage>
  );
}
