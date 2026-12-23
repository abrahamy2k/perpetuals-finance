import Testing

@testable import TradingCore

@Suite("Leverage ruler")
struct RulerMotionTests {
    private func settled(_ ruler: RulerMotion) -> RulerMotion {
        var ruler = ruler
        for _ in 0..<300 { ruler.advance(by: 1 / 60) }
        return ruler
    }

    @Test("It follows the finger one bar per 36 points, and to the left raises it")
    func follows() {
        var ruler = RulerMotion(leverage: 5, maximum: 25)
        ruler.drag(points: -36)
        #expect(ruler.position == 6)
        ruler.drag(points: -90)
        #expect(ruler.position == 7.5)
        #expect(ruler.isChoosing)
        ruler.drag(points: 72)
        #expect(ruler.leverage == 3)
    }

    @Test("Let go still, it settles on the nearest whole step")
    func settles() {
        var ruler = RulerMotion(leverage: 5, maximum: 25)
        ruler.drag(points: -50)
        ruler.release(pointsPerSecond: 0)
        ruler = settled(ruler)
        #expect(ruler.position == 6)
        #expect(!ruler.isMoving)
    }

    @Test("A fling goes on, and never past the ends")
    func flings() {
        var ruler = RulerMotion(leverage: 5, maximum: 25)
        ruler.drag(points: -36)
        ruler.release(pointsPerSecond: -400)
        #expect(settled(ruler).leverage == 10)
        ruler.drag(points: -36)
        ruler.release(pointsPerSecond: -9_000)
        #expect(settled(ruler).leverage == 25)
        ruler.drag(points: 36)
        ruler.release(pointsPerSecond: 9_000)
        #expect(settled(ruler).leverage == 1)
    }

    @Test("Past an end it stretches by less than about a step and comes back")
    func stretches() {
        var ruler = RulerMotion(leverage: 25, maximum: 25)
        ruler.drag(points: -2_000)
        #expect(ruler.position > 25 && ruler.position < 26.2)
        #expect(ruler.leverage == 25)
        ruler.release(pointsPerSecond: 0)
        #expect(settled(ruler).position == 25)
    }

    @Test("A chip glides there without choosing the steps on the way; Reduce Motion stands there at once")
    func glides() {
        var ruler = RulerMotion(leverage: 5, maximum: 80)
        ruler.go(to: 80, animated: true)
        #expect(ruler.isMoving && !ruler.isChoosing)
        #expect(settled(ruler).position == 80)
        ruler.go(to: 10, animated: false)
        #expect(ruler.position == 10 && !ruler.isMoving)
    }

    @Test("A finger takes over a ruler on the move from where it is")
    func interrupts() {
        var ruler = RulerMotion(leverage: 5, maximum: 25)
        ruler.go(to: 25, animated: true)
        for _ in 0..<8 { ruler.advance(by: 1 / 60) }
        let caught = ruler.position
        ruler.drag(points: 0)
        #expect(ruler.position == caught)
        ruler.advance(by: 1)
        #expect(ruler.position == caught)
    }
}
