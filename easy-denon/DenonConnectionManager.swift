import Combine
import Foundation
import Network

class DenonConnectionManager: ObservableObject {
  @Published var feedback: String = ""
  private var port: NWEndpoint.Port = 23
  private var queue = DispatchQueue(label: "DenonConnectionQueue")

  private var ipAddress: String?

  public func setIpAddress(_ ip: String) {
    self.ipAddress = ip
  }

  // Command queue system
  private struct CommandRequest {
    let command: String
    let completion: ((String?) -> Void)?
  }

  private var commandQueue: [CommandRequest] = []
  private var isProcessing = false
  private let queueLock = NSLock()

  func sendCommand(
    _ command: String,
    completion: ((String?) -> Void)? = nil,
  ) {
    let request = CommandRequest(
      command: command,
      completion: completion,
    )

    queueLock.lock()
    commandQueue.append(request)
    let shouldProcess = !isProcessing
    if shouldProcess {
      isProcessing = true
    }
    queueLock.unlock()

    if shouldProcess {
      processNextCommand()
    }
  }

  private func processNextCommand() {
    queueLock.lock()
    guard !commandQueue.isEmpty else {
      isProcessing = false
      queueLock.unlock()
      return
    }
    let request = commandQueue.removeFirst()
    queueLock.unlock()

    executeCommand(request) { [weak self] in
      // Process next command after current one completes
      self?.processNextCommand()
    }
  }

  private func executeCommand(
    _ request: CommandRequest,
    onComplete: @escaping () -> Void
  ) {
    guard let ipAddress = self.ipAddress else {
      DispatchQueue.main.async { [weak self] in
        self?.feedback = "No IP address set."
        request.completion?(nil)
        onComplete()
      }
      return
    }

    print("Executing command: \(request.command) to \(ipAddress)")

    let host = NWEndpoint.Host(ipAddress)
    let connection = NWConnection(host: host, port: port, using: .tcp)

    connection.stateUpdateHandler = { [weak self] state in
      switch state {
      case .ready:
        let data = (request.command + "\r").data(using: .utf8) ?? Data()
        connection.send(
          content: data,
          completion: .contentProcessed { error in
            if let error = error {
              DispatchQueue.main.async {
                self?.feedback = "Send error: \(error.localizedDescription)"
                request.completion?(nil)
                connection.cancel()
                onComplete()
              }
              return
            }
            let expectResponse = request.command.hasSuffix("?")
            if expectResponse {
              self?.receiveResponse(
                connection: connection,
                expectedPrefix: self?.getExpectedPrefix(for: request.command),
                completion: { response in
                  print(
                    "Received response from command \(request.command): \(response ?? "nil")"
                  )
                  DispatchQueue.main.async {
                    self?.feedback = "\(request.command): \(response ?? "nil")"
                    request.completion?(response)
                    connection.cancel()
                    onComplete()
                  }
                }
              )
            } else {
              DispatchQueue.main.async {
                request.completion?(nil)
                connection.cancel()
                onComplete()
              }
            }
          }
        )
      case .failed(let error):
        DispatchQueue.main.async {
          self?.feedback = "Connection failed: \(error.localizedDescription)"
          request.completion?(nil)
          connection.cancel()
          onComplete()
        }
      case .cancelled: break
      default: break
      }
    }
    connection.start(queue: queue)
  }

  private func getExpectedPrefix(for command: String) -> String? {
    // Extract the prefix from query commands to match responses
    if command.hasSuffix("?") {
      return String(command.dropLast())
    }
    return command.prefix(2).description
  }

  private func receiveResponse(
    connection: NWConnection,
    expectedPrefix: String?,
    completion: @escaping (String?) -> Void,
    attempts: Int = 0
  ) {
    guard attempts < 5 else {
      // Give up after 5 attempts
      completion(nil)
      return
    }

    connection.receive(minimumIncompleteLength: 1, maximumLength: 256) {
      [weak self] data, _, _, _ in
      guard let data = data, let response = String(data: data, encoding: .utf8)
      else {
        completion(nil)
        return
      }

      // If we have an expected prefix, check if this response matches
      if let expectedPrefix = expectedPrefix {
        if response.hasPrefix(expectedPrefix) {
          completion(response)
        } else {
          // This is an unsolicited message, try reading again
          print(
            "Skipping unsolicited message: \(response.trimmingCharacters(in: .whitespacesAndNewlines))"
          )
          self?.receiveResponse(
            connection: connection,
            expectedPrefix: expectedPrefix,
            completion: completion,
            attempts: attempts + 1
          )
        }
      } else {
        // No expected prefix, return whatever we got
        completion(response)
      }
    }
  }
}
