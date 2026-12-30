// 公開的一個位址（站上提到一個詞的文章），和後台詞庫的兩個。文章頁的名詞隨 /api/site/items/:id 一起送。
import type { FastifyInstance } from "fastify";
import { looseQuery, sendJsonWithEtag, sendProblem } from "@aihot/api/http/respond";
import { body, orNotFound, page, param, q } from "@aihot/api/routes/admin";
import { adminHandler } from "@aihot/api/routes/admin-auth";
import { siteHandler } from "@aihot/api/routes/site";
import { actorOf } from "@aihot/backend/admin/auth";
import { listTerms, updateTerm } from "../backend/admin.ts";
import { termArticles } from "../backend/store.ts";

const idOf = (value: string) => (/^\d{1,15}$/.test(value) ? Number(value) : NaN);

export function registerGlossary(app: FastifyInstance) {
  app.get("/api/glossary/terms/:id/items", siteHandler(async (req, reply) => {
    const id = idOf(param(req, "id"));
    const found = Number.isNaN(id) ? null : await termArticles(id, Math.min(Math.max(Number(looseQuery(req).page) || 1, 1), 50));
    if (!found) return sendProblem(req, reply, { status: 404, code: "not_found", detail: "term not found", cacheControl: "public, max-age=60" });
    return sendJsonWithEtag(req, reply, found, { etagPrefix: "term", cacheControl: "public, max-age=60, s-maxage=60" });
  }));
  app.get("/api/admin/glossary", adminHandler(async (req) => listTerms({ q: q(req).q, status: q(req).status, page: page(req) })));
  app.patch("/api/admin/glossary/:id", adminHandler(async (req, reply, admin) => orNotFound(req, reply, await updateTerm(idOf(param(req, "id")) || 0, body(req), actorOf(admin)))));
}
