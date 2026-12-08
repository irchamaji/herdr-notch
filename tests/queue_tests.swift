import Foundation

func alert(_ kind: String, _ terminal: String) -> Alert {
    Alert(kind: kind, agent: "a", space: "s", tab: "", message: "", terminal: terminal)
}

func expect(_ queue: AlertQueue, _ current: String?, _ waiting: [String], line: UInt = #line) {
    let got = (queue.current?.terminal, queue.waiting.map(\.terminal))
    precondition(got == (current, waiting), "line \(line): got \(got)")
}

@main struct QueueTests {
    static func main() {
        // Two in a row: the second waits, nothing is lost.
        var q = AlertQueue()
        q.push(alert("done", "a"))
        q.push(alert("done", "b"))
        expect(q, "a", ["b"])

        // Needs-you interrupts a finished one, which is next among the finished.
        q.push(alert("blocked", "c"))
        expect(q, "c", ["a", "b"])
        // Needs-you among themselves are first come, first shown.
        q.push(alert("blocked", "d"))
        q.push(alert("blocked", "e"))
        expect(q, "c", ["d", "e", "a", "b"])

        // One per terminal.
        q.push(alert("done", "d"))
        expect(q, "c", ["e", "a", "b", "d"])

        q.advance()
        expect(q, "e", ["a", "b", "d"])
        q.clear("b")
        expect(q, "e", ["a", "d"])
        q.clear("e")
        expect(q, "a", ["d"])
        q.advance()
        q.advance()
        expect(q, nil, [])

        // Under the pointer nothing is swapped, until it leaves.
        q.push(alert("done", "a"))
        q.push(alert("blocked", "b"), held: true)
        expect(q, "a", ["b"])
        q.clear("a", held: true)
        expect(q, "a", ["b"])
        q.promote(held: false)
        expect(q, "b", ["a"])

        // A late message does not undo a newer one.
        var late = AlertQueue()
        late.clear("a", stamp: 200)
        late.push(alert("blocked", "a"), stamp: 100)
        expect(late, nil, [])
        late.push(alert("blocked", "a"), stamp: 300)
        late.clear("a", stamp: 250)
        expect(late, "a", [])

        precondition(Message(arguments: ["post", "done", "a", "s", "", "", "t"]) != nil)
        precondition(Message(arguments: ["clear", "t", "5"]) == Message(command: .clear("t"), stamp: 5))
        precondition(Message(arguments: ["settings"]) == Message(command: .settings))
        precondition(Message(arguments: ["nope"]) == nil)
        print("queue: ok")
    }
}
