import Foundation

// MARK: - 提示词库
//
// 全部内置在 App 里，离线可用。文案走「任务导向」，不是那种一眼 AI 味的玄学咒语。

struct PromptItem: Identifiable, Hashable {
    let id: String
    let symbol: String
    let title: String
    let subtitle: String
    let category: String
    let text: String
}

enum PromptLibrary {
    static let categories = ["写作", "工作", "编程", "学习", "生活", "翻译"]

    static let all: [PromptItem] = [
        // 写作
        PromptItem(id: "w1", symbol: "doc.text", title: "润色一段话", subtitle: "保留原意，改掉啰嗦", category: "写作",
                   text: "帮我把下面这段话润色一下：保持原意不变，去掉啰嗦和重复，句子更短更有力，语气客观。改完告诉我你改了哪几处。\n\n"),
        PromptItem(id: "w2", symbol: "text.alignleft", title: "压缩到 100 字", subtitle: "长文摘要", category: "写作",
                   text: "把下面的内容压缩成 100 字以内的摘要，只保留结论和关键数据，不要评价：\n\n"),
        PromptItem(id: "w3", symbol: "envelope", title: "写一封邮件", subtitle: "正式但不生硬", category: "写作",
                   text: "帮我写一封邮件，收件人是「」，目的是「」。要求：开头一句话说明来意，中间给结论和必要背景，结尾给出明确的下一步。不要客套话。\n"),
        PromptItem(id: "w4", symbol: "megaphone", title: "改写成口语", subtitle: "适合念出来", category: "写作",
                   text: "把下面这段文字改写成口语表达，适合直接念出来：句子短、少用书面词、不用分号。\n\n"),
        PromptItem(id: "w5", symbol: "list.bullet", title: "列提纲", subtitle: "先结构后内容", category: "写作",
                   text: "给「」这个主题列一个写作提纲：三级以内，每级 3-5 条，条目之间要有逻辑递进，不要并列堆砌。\n"),
        PromptItem(id: "w6", symbol: "quote.bubble", title: "换个说法", subtitle: "给 3 个版本", category: "写作",
                   text: "把下面这句话换 3 种说法，分别偏正式、偏口语、偏简洁，意思不能变：\n\n"),
        PromptItem(id: "w7", symbol: "pencil.and.outline", title: "改错别字", subtitle: "只改错，不改风格", category: "写作",
                   text: "找出下面这段文字里的错别字、标点和语病，逐条列出来并给出修改建议，不要重写整段：\n\n"),

        // 工作
        PromptItem(id: "b1", symbol: "checklist", title: "拆解成任务", subtitle: "目标 → 可执行清单", category: "工作",
                   text: "把「」这个目标拆成可执行的任务清单：每条都能在一天内完成，标注前后依赖，最后指出最可能卡住的地方。\n"),
        PromptItem(id: "b2", symbol: "chart.bar", title: "周报", subtitle: "结论先行", category: "工作",
                   text: "根据下面的零散记录写一份周报：先说结论和进展，再说问题和风险，最后是下周计划。不要流水账。\n\n"),
        PromptItem(id: "b3", symbol: "person.2", title: "会议纪要", subtitle: "谁、做什么、什么时候", category: "工作",
                   text: "把下面的会议记录整理成纪要：分成「结论」「待办（负责人 + 截止时间）」「待定问题」三块，不要复述过程。\n\n"),
        PromptItem(id: "b4", symbol: "arrow.triangle.branch", title: "方案对比", subtitle: "给推荐并说明理由", category: "工作",
                   text: "针对「」给出 3 个可行方案，用表格对比成本、周期、风险，最后给出你的推荐和理由。\n"),
        PromptItem(id: "b5", symbol: "hand.raised", title: "预演反对意见", subtitle: "提前想好怎么答", category: "工作",
                   text: "我准备推进「」，请列出别人最可能提出的 5 个反对意见，按杀伤力排序，并给每个意见一句回应。\n"),
        PromptItem(id: "b6", symbol: "magnifyingglass", title: "复盘", subtitle: "事实 → 原因 → 改进", category: "工作",
                   text: "帮我复盘这件事：先只写事实（发生了什么、数据如何），再分析原因（区分可控/不可控），最后给 3 条下次能改的具体动作。\n\n"),
        PromptItem(id: "b7", symbol: "doc.badge.gearshape", title: "写成需求文档", subtitle: "给开发看的", category: "工作",
                   text: "把「」写成一页需求文档：背景、目标、范围（做什么/不做什么）、核心流程、验收标准。用词具体，不写空话。\n"),

        // 编程
        PromptItem(id: "c1", symbol: "chevron.left.forwardslash.chevron.right", title: "解释这段代码", subtitle: "逐段讲清楚", category: "编程",
                   text: "解释下面这段代码：先一句话说它干什么，再按执行顺序讲关键步骤，最后指出可能的坑。不要逐行翻译语法。\n\n"),
        PromptItem(id: "c2", symbol: "ladybug", title: "定位 bug", subtitle: "先假设再验证", category: "编程",
                   text: "这段代码的行为是「」，期望是「」。请列出最可能的 3 个原因，按可能性排序，并给出验证每个原因的最小改动。\n\n"),
        PromptItem(id: "c3", symbol: "arrow.triangle.2.circlepath", title: "重构", subtitle: "行为不变，结构更清楚", category: "编程",
                   text: "重构下面的代码：保持外部行为完全不变，减少嵌套、拆掉重复、命名更准确。改完说明每处改动的理由。\n\n"),
        PromptItem(id: "c4", symbol: "text.magnifyingglass", title: "写单元测试", subtitle: "覆盖边界", category: "编程",
                   text: "给下面这个函数写单元测试：正常路径、边界值、异常输入各覆盖到，用「」测试框架。\n\n"),
        PromptItem(id: "c5", symbol: "doc.plaintext", title: "写注释", subtitle: "说为什么，不说是什么", category: "编程",
                   text: "给下面的代码补注释：只在别人会困惑的地方写，解释「为什么这么做」，不解释语法。\n\n"),
        PromptItem(id: "c6", symbol: "terminal", title: "命令行怎么写", subtitle: "给命令 + 解释", category: "编程",
                   text: "在「」系统上，我要「」。给出可直接执行的命令，并逐段解释每个参数的作用，以及可能的风险。\n"),
        PromptItem(id: "c7", symbol: "square.stack.3d.up", title: "选技术方案", subtitle: "带取舍", category: "编程",
                   text: "我要做「」，候选方案是「」。从复杂度、维护成本、生态、性能四个角度对比，给出推荐，并说明什么情况下该选另一个。\n"),

        // 学习
        PromptItem(id: "s1", symbol: "graduationcap", title: "讲给我听", subtitle: "由浅入深", category: "学习",
                   text: "用初中生能听懂的话解释「」：先打个比方，再说原理，最后说它解决什么问题。不要堆术语。\n"),
        PromptItem(id: "s2", symbol: "questionmark.circle", title: "出题考我", subtitle: "10 道，带答案", category: "学习",
                   text: "围绕「」出 10 道题：6 道基础、3 道应用、1 道综合。先只给题目，我答完你再给答案和讲解。\n"),
        PromptItem(id: "s3", symbol: "map", title: "画知识地图", subtitle: "谁依赖谁", category: "学习",
                   text: "把「」这个领域的知识画成树状结构：从最基础的到最上层的应用，标出每层必须先掌握什么。\n"),
        PromptItem(id: "s4", symbol: "book", title: "读书笔记", subtitle: "提炼可复用的观点", category: "学习",
                   text: "把下面的内容整理成读书笔记：3 个核心观点 + 每个观点的一句证据 + 一条我能马上用上的做法。\n\n"),
        PromptItem(id: "s5", symbol: "lightbulb", title: "费曼检验", subtitle: "看你是不是真懂", category: "学习",
                   text: "我用自己的话解释「」，你看有没有讲错或讲漏，指出我理解不到位的地方，并补一个我没想到的角度。\n\n"),

        // 生活
        PromptItem(id: "l1", symbol: "fork.knife", title: "今天吃什么", subtitle: "按现有食材出菜", category: "生活",
                   text: "冰箱里有「」，20 分钟内能做好的菜，给 3 个选择，每个写清步骤和火候。\n"),
        PromptItem(id: "l2", symbol: "figure.walk", title: "周末安排", subtitle: "别太累", category: "生活",
                   text: "帮我安排一个周末：在「」城市，预算「」，不想太赶，其中要有一段安静的独处时间。给出时间和地点。\n"),
        PromptItem(id: "l3", symbol: "cart", title: "买东西怎么选", subtitle: "给判断标准", category: "生活",
                   text: "我要买「」，预算「」。告诉我该看哪 3 个参数、哪些是智商税、在什么价位开始不值得加钱。\n"),
        PromptItem(id: "l4", symbol: "heart.text.square", title: "把话说得委婉", subtitle: "不伤人也不含糊", category: "生活",
                   text: "我想对「」说「」，但不想让对方难堪。给 2 个说法，一个更委婉，一个更直接但礼貌。\n"),

        // 翻译
        PromptItem(id: "t1", symbol: "character.book.closed", title: "翻译成英文", subtitle: "地道，不是直译", category: "翻译",
                   text: "把下面这段翻译成英文：用母语者的表达习惯，不要逐字直译，专有名词保留原文。译完指出你调整过语气的地方。\n\n"),
        PromptItem(id: "t2", symbol: "character.bubble", title: "翻译成中文", subtitle: "通顺优先", category: "翻译",
                   text: "把下面这段翻译成中文：读起来要像中文写的，长句拆开，被动改主动。\n\n"),
        PromptItem(id: "t3", symbol: "textformat", title: "中英对照", subtitle: "逐句对齐", category: "翻译",
                   text: "把下面这段做成中英对照：一句原文一行译文，方便我对照学习。\n\n"),
        PromptItem(id: "t4", symbol: "globe", title: "解释英文表达", subtitle: "为什么这么说", category: "翻译",
                   text: "解释这个英文表达「」：字面意思、实际语气、什么场合用、有没有更地道的替代。给我两个例句。\n")
    ]

    static func items(in category: String) -> [PromptItem] {
        all.filter { $0.category == category }
    }
}
