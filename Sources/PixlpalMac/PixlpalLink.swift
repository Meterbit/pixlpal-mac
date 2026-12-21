// The Pixlpal's Now Playing API (firmware nwp_Mac.h): pairing, and the reports that carry the knob's commands back.
import Foundation

enum LinkError: Error {
    case notPaired              // 401: the key was forgotten on the Pixlpal
    case busy                   // 409: another Mac is pairing
    case wrongCode              // 403
    case gone                   // 410: the pairing ended or timed out
    case failed(String)
}

final class PixlpalLink {
    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 3
        c.httpMaximumConnectionsPerHost = 1
        c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()

    private func post(_ base: URL, _ path: String, _ body: [String: Any], token: String? = nil,
                      done: @escaping (Result<[String: Any], LinkError>) -> Void) {
        var r = URLRequest(url: base.appendingPathComponent(path))
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token = token { r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        r.httpBody = try? JSONSerialization.data(withJSONObject: body)
        session.dataTask(with: r) { data, response, error in
            let json = (data.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]) ?? [:]
            let result: Result<[String: Any], LinkError>
            if let error = error { result = .failure(.failed(error.localizedDescription)) }
            else {
                switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
                case 200: result = .success(json)
                case 401: result = .failure(.notPaired)
                case 403: result = .failure(.wrongCode)
                case 409: result = .failure(.busy)
                case 410: result = .failure(.gone)
                default: result = .failure(.failed(json["error"] as? String ?? "no answer"))
                }
            }
            DispatchQueue.main.async { done(result) }
        }.resume()
    }

    /// Asks to pair: the Pixlpal shows a code. Gives the pairing's ID for confirm().
    func pair(_ base: URL, macName: String, done: @escaping (Result<String, LinkError>) -> Void) {
        post(base, "np/pair", ["name": macName]) { r in
            done(r.flatMap { j in (j["pairing"] as? String).map { .success($0) } ?? .failure(.failed("no pairing")) })
        }
    }

    /// The code typed by the user: the key.
    func confirm(_ base: URL, pairing: String, code: String, done: @escaping (Result<String, LinkError>) -> Void) {
        post(base, "np/pair/confirm", ["pairing": pairing, "code": code]) { r in
            done(r.flatMap { j in (j["token"] as? String).map { .success($0) } ?? .failure(.failed("no key")) })
        }
    }

    /// Reports what plays (nil: nothing). Gives the knob's commands since the last report.
    func report(_ base: URL, token: String, track: Track?, volume: Double?, done: @escaping (Result<[Command], LinkError>) -> Void) {
        var body: [String: Any] = ["volume": volume ?? -1]
        if let t = track {
            body["player"] = t.player
            body["state"] = t.playing ? "playing" : "paused"
            body["title"] = t.title
            body["artist"] = t.artist
            body["album"] = t.album
            body["elapsed"] = t.elapsed
            body["duration"] = t.duration
        } else {
            body["state"] = "stopped"
        }
        post(base, "np/state", body, token: token) { r in
            done(r.map { j in ((j["commands"] as? [String]) ?? []).compactMap(Command.init(rawValue:)) })
        }
    }
}
