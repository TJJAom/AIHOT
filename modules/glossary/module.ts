// 名詞解釋：文章裡讀者可能看不懂的公司、術語與模型，點一下看一句白話解釋，再點一下開維基百科或官網。
import { defineModule } from "@aihot/contracts/modules";

export default defineModule({
  name: "glossary",
  adminPages: [{ path: "glossary", file: "web/admin.tsx", label: "名詞解釋" }],
});
