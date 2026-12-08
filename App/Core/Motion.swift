import CoreMotion
import Observation

/// Гироскоп для эффекта наклона фото. Один источник на всё приложение, 30 Гц, сглаживание.
@Observable
final class Motion {
    var roll: CGFloat = 0     // -1…1
    var pitch: CGFloat = 0
    @ObservationIgnored private let manager = CMMotionManager()
    @ObservationIgnored private var base: (roll: Double, pitch: Double)?

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 30
        manager.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let self, let a = m?.attitude else { return }
            // первая позиция — «нейтральная», наклон считается от неё
            if self.base == nil { self.base = (a.roll, a.pitch) }
            let r = max(-1, min(1, (a.roll - self.base!.roll) / 0.5))
            let p = max(-1, min(1, (a.pitch - self.base!.pitch) / 0.5))
            self.roll = self.roll * 0.8 + CGFloat(r) * 0.2
            self.pitch = self.pitch * 0.8 + CGFloat(p) * 0.2
            // медленно подтягиваем нейтраль к текущему положению руки
            self.base = (self.base!.roll * 0.995 + a.roll * 0.005, self.base!.pitch * 0.995 + a.pitch * 0.005)
        }
    }
    func stop() { manager.stopDeviceMotionUpdates(); base = nil }
}
