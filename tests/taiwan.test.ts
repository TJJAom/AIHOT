// 讀者看到的字：簡體轉台灣正體，大陸用語換成台灣的說法；繁體原本就對的字不動。
import assert from "node:assert/strict";
import { test } from "node:test";
import { taiwanDeep, taiwanText, toTraditional } from "@aihot/backend/lib/taiwan";

test("來源的簡體原題與作者轉成繁體", () => {
  assert.equal(taiwanText("高德发布具身仿真平台ABot-Sim 0，打通具身仿真训练全链路，真机补拣货成功率超90%"), "高德發布具身模擬平台ABot-Sim 0，打通具身模擬訓練全鏈路，實機補揀貨成功率超90%");
  assert.equal(taiwanText("威云创达 Day 0 完成支持"), "威雲創達 Day 0 完成支持");
  assert.equal(toTraditional("量子位的朋友们"), "量子位的朋友們");
});

test("繁體裡夾著簡體字，只換那幾個字", () => {
  assert.equal(taiwanText("B站「AI无限竞技场」年度測評趨勢：00後創作者占比逾半，生活興趣類測評更受青睞"), "B站「AI無限競技場」年度測評趨勢：00後創作者占比逾半，生活興趣類測評更受青睞");
  assert.equal(taiwanText("在補貨與拣貨測試中，台灣的皇后、公里、岩石、范先生與沈先生都不變"), "在補貨與揀貨測試中，台灣的皇后、公里、岩石、范先生與沈先生都不變");
});

test("大陸用語換成台灣的說法，跨在兩個詞中間的不誤換", () => {
  assert.equal(taiwanText("特朗普稱英偉達的芯片供用戶使用，據報道調用接口"), "川普稱輝達的晶片供使用者使用，據報導呼叫介面");
  assert.equal(taiwanText("多智能體系統與無人智能體系"), "多智慧體系統與無人智能體系");
  assert.equal(taiwanText("智能體能夠協助智能體能訓練"), "智慧體能夠協助智能體能訓練");
  assert.equal(taiwanText("生成代碼的可編程工具讓休眠神經元重編程"), "生成程式碼的可程式化工具讓休眠神經元重新編程");
  for (const same of ["電視頻道", "聲音頻率", "國內存在", "模仿真實世界", "真機器人", "強調用戶端", "使用戶外裝置", "直接口頭說明", "明顯存在", "供應鏈接連斷貨", "預報道路狀況", "編程式", "OpenAI 發布 GPT-6.2 模型", "神祕的污染", "無人智能體系", "智算數據集團", "騰訊視頻", "跨海通道接口", "調用發射資源", "交給么子", "仁淀號", "以 ANT 代碼掛牌", "申報代碼", "不需撰寫應用程式程式碼"]) assert.equal(taiwanText(same), same);
});

test("斷詞與字形：整段簡體照詞轉，繁體裡的兩用字不動", () => {
  assert.equal(taiwanText("@战友们，感冒后不要盲目使用，牢牢把握发展主动"), "@戰友們，感冒後不要盲目使用，牢牢把握發展主動");
  assert.equal(taiwanText("出席克里米亞平台峰會，網推主「台湾史」與歼-20A 模擬仿真平台"), "出席克里米亞平台峰會，網推主「台灣史」與殲-20A 模擬平台");
});

test("重複套用結果不變；JSON 只換文字、不動結構", () => {
  const once = taiwanText("谷歌的服务器支持视频和音频，内存与显卡不足");
  assert.equal(taiwanText(once), once);
  assert.deepEqual(taiwanDeep({ a: ["網絡", 1, null], b: { 網絡: true } }), { a: ["網路", 1, null], b: { 網絡: true } });
});
