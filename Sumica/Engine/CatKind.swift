/// 部屋の猫の柄。選んだ1つだけを覚えておく
nonisolated enum CatKind: String, CaseIterable, Identifiable, Sendable {
    case grayWhite, white, black, orange, brownTabby, silverTabby, calico, tortoiseshell, tuxedo, siamese

    var id: Self { self }
}
