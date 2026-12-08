/** @type {import('./_venera_.js')} */

class Manjiemao extends ComicSource {
    name = "漫界猫";
    key = "manjiemao";
    version = "1.0.1";
    minAppVersion = "1.2.2";
    url = "https://cdn.jsdelivr.net/gh/Walter498/Venera-Max@main/manjiemao.js";

    static api = "https://api.manjiemao.com";
    static token = "0hGoWFfXxlwM6G1arw2zSzqTQ+mbgIFx2Sn3t927gaByBnJRRHNYZEq//ax9PN0GbcRSUBNIFUo/WpQDwyWN1w==";
    static auth = "Sh/9lJ6ZejCfLlYj398+mw==";

    static headers() {
        const h = {
            "user-agent": "com.jmlide.ddmanager(0.0.5)/iOS 17.3 (Build 5) Apple/iPhone16,2",
            "version": "0.0.5",
            "buildnumber": "5",
            "platform": "ios"
        };
        if (Manjiemao.auth) h["auth"] = Manjiemao.auth;
        h["token"] = Manjiemao.token;
        return h;
    }

    static async call(path, method, body) {
        let res;
        if (method === "POST") {
            const h = Manjiemao.headers();
            h["content-type"] = "application/json";
            res = await Network.post(Manjiemao.api + path, h, body || "");
        } else {
            res = await Network.get(Manjiemao.api + path, Manjiemao.headers());
        }
        if (res.status !== 200) throw new Error("HTTP " + res.status + " " + path);
        const j = JSON.parse(res.body);
        if (!Manjiemao.auth && j.data && j.data.auth) Manjiemao.auth = j.data.auth;
        return j;
    }

    static parseComic(m) {
        return new Comic({
            id: String(m.mangaId),
            title: m.mangaName || "",
            subTitle: m.author || "",
            cover: m.mangaCover || ("https://api.manjiemao.com/comic/" + m.mangaId + "/cover.jpg"),
            tags: [],
            description: m.description || ""
        });
    }

    async init() {
        try {
            await Manjiemao.call("/init", "POST", JSON.stringify({
                platform: "ios",
                version: "0.0.5",
                firebaseId: Manjiemao.token,
                base: "",
                baseToken: ""
            }));
        } catch (e) {}
    }

    explore = [
        {
            title: "推荐",
            type: "multiPageComicList",
            load: async (page) => {
                const j = await Manjiemao.call("/HomePageData", "GET");
                const d = j.data || {};
                const list = (d.todayRecommendations || []).concat(d.recentlyUpdated || []);
                const out = [];
                for (const m of list) out.push(Manjiemao.parseComic(m));
                return { comics: out, maxPage: 1 };
            }
        }
    ];

    search = {
        load: async (keyword, options, page) => {
            const j = await Manjiemao.call("/searchManga?searchString=" + encodeURIComponent(keyword) + "&page=" + (page || 1), "GET");
            const arr = Array.isArray(j.data) ? j.data : [];
            return { comics: arr.map(Manjiemao.parseComic), maxPage: 1 };
        }
    };

    comic = {
        loadInfo: async (id) => {
            const j = await Manjiemao.call("/ComicDetail?mangaId=" + id, "GET");
            const d = j.data || {};
            const chapters = {};
            const list = d.pageList || d.pageInfoList || d.chapters || [];
            for (const p of list) {
                const key = String(p.pagePath || p.pageId);
                chapters[key] = p.pageName || ("第" + key + "话");
            }
            const tags = {};
            if (d.author) tags["作者"] = [d.author];
            if (d.status) tags["状态"] = [d.status];
            return new ComicDetails({
                title: d.mangaName || "",
                cover: d.mangaCover || "",
                description: d.description || "",
                tags: tags,
                chapters: chapters
            });
        },

        loadEp: async (comicId, epId) => {
            const j = await Manjiemao.call("/mangaPageDetail?pageId=" + epId, "GET");
            const raw = JSON.stringify(j);
            const hit = raw.match(/https?:\/\/[^"\\]+\.app\.webp/g) || [];
            if (hit.length) return { images: hit };
            const d = j.data || {};
            const tk = d.imageToken || d.token || "";
            const count = d.imageCount || d.pageCount || 0;
            const out = [];
            if (d.mangaId && tk && count) {
                for (let i = 1; i <= count; i++) {
                    out.push("https://api.manjiemao.com/comic/" + d.mangaId + "/" + tk + "/" + String(i).padStart(4, "0") + ".app.webp");
                }
            }
            return { images: out };
        }
    };
}
