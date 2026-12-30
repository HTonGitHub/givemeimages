import SwiftUI

struct HomeView: View {
    @ObservedObject var model: HomeViewModel
    @EnvironmentObject private var prefs: Prefs
    @EnvironmentObject private var router: AppRouter
    @Environment(\.theme) private var theme

    @State private var starTrigger = 0
    @FocusState private var linkFieldFocused: Bool

    var body: some View {
        ZStack {
            AppBackground()

            GeometryReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        topBar

                        Spacer(minLength: 28)

                        titleBlock

                        linkField
                            .padding(.top, 30)

                        actionRow
                            .padding(.top, 14)

                        if model.isPreviewing || model.preview != nil {
                            LinkPreviewCard(
                                preview: model.preview,
                                sourceName: model.previewSourceName,
                                isLoading: model.isPreviewing
                            )
                            .padding(.top, 18)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }

                        statusBlock
                            .padding(.top, 16)

                        Spacer(minLength: 28)
                    }
                    .frame(minHeight: proxy.size.height, alignment: .center)
                    .padding(.horizontal, 24)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
    }

    private var topBar: some View {
        HStack {
            Spacer()
            Button {
                router.push(.settings)
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("设置")
        }
        .padding(.top, 4)
    }

    private var titleBlock: some View {
        VStack(spacing: 10) {
            ZStack {
                Text("\(model.greeting)！想要什么图片？")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(theme.textPrimary)
                    .multilineTextAlignment(.center)
                    .overlay {
                        StarBurstView(trigger: starTrigger)
                            .allowsHitTesting(false)
                    }
            }

            if model.detectedHint {
                Text("检测到新链接！点击“开始”获取图片")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.accent)
            } else {
                Text("复制公众号文章链接，回到本应用即可自动采集")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textSecondary)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: model.detectedHint)
    }

    private var linkField: some View {
        HStack(spacing: 8) {
            TextField("粘贴或输入文章链接", text: $model.linkText)
                .font(.system(size: 14))
                .foregroundStyle(theme.textPrimary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .submitLabel(.go)
                .focused($linkFieldFocused)
                .onSubmit { beginCrawl() }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(theme.fieldFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(theme.divider, lineWidth: 1)
        )
    }

    private var actionRow: some View {
        HStack(spacing: 12) {
            Button {
                linkFieldFocused = false
                model.pasteFromClipboard()
            } label: {
                Text("粘贴")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(theme.accent)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(
                        Capsule().fill(theme.accentSoft)
                    )
            }

            Button {
                beginCrawl()
            } label: {
                HStack(spacing: 8) {
                    if model.isCollecting {
                        ProgressView()
                            .tint(.white)
                            .scaleEffect(0.85)
                    }
                    Text(model.isCollecting ? "采集中" : "开始")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(
                    Capsule().fill(theme.accent.opacity(model.isCollecting ? 0.7 : 1))
                )
            }
            .disabled(model.isCollecting)
        }
    }

    private var statusBlock: some View {
        VStack(spacing: 8) {
            if let message = model.statusMessage {
                Text(message)
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textSecondary)
                    .multilineTextAlignment(.center)
            }
            if model.items.isEmpty == false, !model.isCollecting {
                Button {
                    router.push(.gallery)
                } label: {
                    Text("查看已采集的 \(model.items.count) 张图片")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(theme.accent)
                }
            }
        }
        .animation(.easeInOut(duration: 0.2), value: model.statusMessage)
    }

    private func beginCrawl() {
        linkFieldFocused = false
        starTrigger += 1
        model.startCrawl()
    }
}
