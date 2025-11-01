import Foundation
import Network
import Combine

class DenonConnectionManager: ObservableObject {
    @Published var feedback: String = ""
    private var port: NWEndpoint.Port = 23
    private var queue = DispatchQueue(label: "DenonConnectionQueue")
    
    // Only allow flat numbers for volume commands
    func sendCommand(_ command: String, expectResponse: Bool = false, completion: ((String?) -> Void)? = nil, ipAddress: String) {
        guard !ipAddress.isEmpty else {
            feedback = "No IP address set."
            completion?(nil)
            return
        }
        let host = NWEndpoint.Host(ipAddress)
        let connection = NWConnection(host: host, port: port, using: .tcp)
        connection.stateUpdateHandler = { [weak self] state in
            DispatchQueue.main.async {
                switch state {
                case .ready:
                    let data = (command + "\r").data(using: .utf8) ?? Data()
                    connection.send(content: data, completion: .contentProcessed { error in
                        if let error = error {
                            DispatchQueue.main.async {
                                self?.feedback = "Send error: \(error.localizedDescription)"
                                completion?(nil)
                                connection.cancel()
                            }
                            return
                        }
                        if expectResponse {
                            connection.receive(minimumIncompleteLength: 1, maximumLength: 32) { data, _, _, _ in
                                DispatchQueue.main.async {
                                    let response = data.flatMap { String(data: $0, encoding: .utf8) }
                                    completion?(response)
                                    connection.cancel()
                                }
                            }
                        } else {
                            DispatchQueue.main.async {
                                completion?(nil)
                                connection.cancel()
                            }
                        }
                    })
                case .failed(let error):
                    self?.feedback = "Connection failed: \(error.localizedDescription)"
                    completion?(nil)
                    connection.cancel()
                case .cancelled:
                    break
                default:
                    break
                }
            }
        }
        connection.start(queue: queue)
    }
}
