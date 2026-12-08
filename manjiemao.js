/**
 * 漫界猫（manjiemao）VeneraX 源
 *
 * 依据：Frida 在本机 APP 进程内 hook write()，抓到其明文 HTTP 请求头与响应 JSON。
 * 已确证（2026-12-08）：
 *   POST /init                 {"platform":"ios","version":"0.0.5","firebaseId":"<token>","base":"","baseToken":""}
 *   GET  /getUserInfo          -> data{userId,userName,displayName,auth,email}
 *   GET  /HomePageData         -> data{announcement,todayRecommendations,recentlyUpdated,recentlyCreated,mostPopular,...}
 *   GET  /ComicDetail?mangaId= -> 详情（含章节列表）
 *   GET  /mangaPageDetail?pageId= -> 章节页（含图片 URL）
 *   图片 https://api.manjiemao.com/comic/<mangaId>/<token>/<page4>.app.webp
 *        或 https://data.manjiemao.com/...（同路径）
 *
 * 请求头（APP 原样）：
 *   user-agent: com.jmlide.ddmanager(0.0.5)/iOS 17.3 (Build 5) Apple/iPhone16,2
 *   version: 0.0.5   buildnumber: 5   platform: ios
 *   auth: <由 /init 返回>   token: <firebaseId 设备令牌>
 *   preparedata / xdevicedata / xdevicedatac: 章节页附带
 */
class Manjiemao extends ComicSource {
    name = "漫界猫"
    key = "manjiemao"
    version = "0.2.0"
    minAppVersion = "1.0.0"
    url = "https://www.manjiemao.com"

    apiBase = "https://api.manjiemao.com"

    // 设备令牌（APP 的 firebaseId）。失效时可在 APP 内重新获取，见 RE_NOTES。
    deviceToken = "0hGoWFfXxlwM6G1arw2zSzqTQ+mbgIFx2Sn3t927gaByBnJRRHNYZEq//ax9PN0GbcRSUBNIFUo/WpQDwyWN1w=="

    authValue = ""

    baseHeaders = {
        "user-agent": "com.jmlide.ddmanager(0.0.5)/iOS 17.3 (Build 5) Apple/iPhone16,2",
        "version": "0.0.5",
        "buildnumber": "5",
        "platform": "ios",
        "accept-encoding": "gzip"
    }

    headers() {
        return Object.assign({}, this.baseHeaders, { auth: this.authValue, token: this.deviceToken })
    }

    async init() {
        if (this.authValue) return
        const body = JSON.stringify({
            platform: "ios",
            version: "0.0.5",
            firebaseId: this.deviceToken,
            base: "",
            baseToken: ""
        })
        const res = await Network.post(this.apiBase + "/init", Object.assign({
            "content-type": "application/json"
        }, this.headers()), body)
        if (res.status !== 200) throw new Error("init HTTP " + res.status)
        const j = JSON.parse(res.body)
        if (!j.data || !j.data.auth) throw new Error("init 未返回 auth")
        this.authValue = j.data.auth
    }

    async request(path) {
        await this.init()
        const res = await Network.get(this.apiBase + path, this.headers())
        if (res.status !== 200) {
            throw new Error("HTTP " + res.status + " @ " + path + " :: " + String(res.body).slice(0, 160))
        }
        try {
            return JSON.parse(res.body)
        } catch (e) {
            throw new Error("非 JSON @ " + path)
        }
    }

    toComic(m) {
        return new Comic({
            id: String(m.mangaId),
            title: m.mangaName || "",
            cover: m.mangaCover || ("https://api.manjiemao.com/comic/" + m.mangaId + "/cover.jpg"),
            tags: m.categoryList ? m.categoryList.map(x => x.categoryName || x.name || "") : [],
            description: m.description || ""
        })
    }

    explore = [
        {
            title: "推荐",
            load: async () => {
                const j = await this.request("/HomePageData")
                const d = j.data || {}
                const list = (d.todayRecommendations || d.mostPopular || []).concat(d.recentlyUpdated || [])
                const seen = new Set()
                const out = []
                for (const m of list) {
                    const id = String(m.mangaId)
                    if (seen.has(id)) continue
                    seen.add(id)
                    out.push(this.toComic(m))
                }
                return out
            }
        }
    ]

    async search(keyword, options, page) {
        const j = await this.request("/searchManga?searchString=" + encodeURIComponent(keyword) + "&page=" + page)
        const arr = Array.isArray(j.data) ? j.data : (j.data && j.data.list) || []
        return { comics: arr.map(m => this.toComic(m)), hasMore: arr.length >= 20 }
    }

    async comicDetail(id) {
        const j = await this.request("/ComicDetail?mangaId=" + id)
        const d = j.data || {}
        const comics = this.toComic(d)
        const chapters = []
        const pages = d.pageList || d.pageInfoList || d.chapters || []
        for (const p of pages) {
            chapters.push(new Chapter({
                id: String(p.pageId),
                title: p.pageName || p.pagePath || "",
                uploadTime: p.updateDate || ""
            }))
        }
        return { comic: comics, chapters: chapters }
    }

    async chapterImages(pageId) {
        const j = await this.request("/mangaPageDetail?pageId=" + pageId)
        // 图片地址在响应里以完整 URL 形式出现，直接抽取，不依赖具体字段名
        const raw = JSON.stringify(j)
        const urls = raw.match(/https?:\/\/[^"\\]+\.app\.webp/g) || []
        if (urls.length) return urls
        // 退路：用 mangaId + token 自行拼接
        const d = j.data || {}
        const mangaId = d.mangaId
        const token = d.imageToken || d.token || d.pageToken
        const count = d.imageCount || d.pageCount || d.totalImage || 0
        if (!mangaId || !token || !count) throw new Error("章节返回里没有图片地址")
        const host = "https://api.manjiemao.com"
        const out = []
        for (let i = 1; i <= count; i++) {
            out.push(host + "/comic/" + mangaId + "/" + token + "/" + String(i).padStart(4, "0") + ".app.webp")
        }
        return out
    }

    async chapter(id, pageId) {
        const images = await this.chapterImages(pageId)
        return { images: images }
    }
}
