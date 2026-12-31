import RealityKit
import simd

/// 猫の姿。体と顔をひとそろいにして、柄を着せ、姿勢のとおりに見せる。
/// どこにいて何をするかは知らないので、部屋にも、選ぶ画面の写真にも使える
final class CatFigure {
    /// 体の形。用意に時間がかかるので、裏で1度だけ作り、どの猫でも使い回す
    static let mold = Task { await PetBody.Mold.make(.cat) }

    let entity = Entity()
    /// 毛先まで描くか。遠くて見えないときは省く
    var isFluffy: Bool {
        get { body.isFluffy }
        set { body.isFluffy = newValue }
    }

    private let body: PetBody, face = CatFace()

    init?(_ mold: PetBody.Mold) {
        guard let body = PetBody(mold) else { return nil }
        self.body = body
        face.fit(to: mold.opened, body.hairColor)
        for part in [body.entity, face.entity] + face.tufts { entity.addChild(part) }
    }

    func wear(_ kind: CatKind) {
        let coat = CatCoat.of(kind)
        body.wear(coat.look(on: body.mold.shape))
        face.wear(coat.paint)
    }

    /// `smile` はうれしさで上がる下のまぶた、`pupil` はひとみの広さ、`swell` は息を吸ったときの胴のふくらみ
    func take(_ pose: PetPose, smile: Float, pupil: Float, swell: Float = 0) {
        let frame = PetFrame(pose, .cat)
        body.apply(frame, swell: swell)
        face.look(lid: pose.lid, smile: smile, pupil: pupil)
        face.follow(frame)
    }
}
