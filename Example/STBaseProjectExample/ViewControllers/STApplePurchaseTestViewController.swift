//
//  STApplePurchaseTestViewController.swift
//  STBaseProjectExample
//
//  Created by 寒江孤影 on 2026/11/3.
//

import UIKit
import STBaseProject
import STApplePurchase

/// 演示 STApplePurchase 的核心用法：加载商品、购买消耗型商品、恢复购买。
///
/// 真机使用内置的 App Store Connect 商品 ID（`consumableProductID`），
/// 不需要服务器；真机沙盒测试需要 Scheme 的 Run > Options > StoreKit Configuration 设为 None。
/// 模拟器不使用内置 ID，商品 ID 由服务器下发（`STApplePurchase/Server` 的 `GET /api/products`），
/// 需要先点「从服务器获取商品 ID」，并把 StoreKit Configuration 设为 `STBaseProjectExample.storekit`。
class STApplePurchaseTestViewController: BaseViewController {

    private let manager = STApplePurchaseManager()
    private var loadedProducts: [STApplePurchaseProduct] = []
    private var logLines: [String] = []

    private static let consumableProductID = "com.marsaidata.wwww.unlock.voucher"

    /// 真机用内置 ID，模拟器等服务器下发。
    private var productIDs: [String] = STApplePurchaseTestViewController.isSimulator ? [] : [STApplePurchaseTestViewController.consumableProductID]
    /// 默认是 `Server/start.sh` 启动服务时监听的地址（`PORT` 未设置时为 5000）。
    private var lastProductServer = "http://127.0.0.1:5000"

    private static func isLoopbackServer(_ server: String) -> Bool {
        let host = URLComponents(string: server.trimmingCharacters(in: .whitespacesAndNewlines))?.host
        return ["127.0.0.1", "localhost", "[::1]"].contains(host?.lowercased() ?? "")
    }

    private static var isSimulator: Bool {
        #if targetEnvironment(simulator)
        true
        #else
        false
        #endif
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.titleLabel.text = "内购功能测试"
        self.manager.logger = self
        self.manager.startListeningForTransactionUpdates()
        self.buildUI()
    }

    private func buildUI() {
        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        self.view.addSubview(scrollView)

        let stackView = UIStackView()
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.axis = .vertical
        stackView.alignment = .fill
        stackView.spacing = 12
        scrollView.addSubview(stackView)

        self.addSection(title: "商品与购买", actions: [
            (String(localized: "从服务器获取商品 ID"), #selector(self.showProductIDFetch)),
            ("加载商品列表", #selector(self.loadProducts)),
            ("购买商品", #selector(self.purchaseConsumable)),
            ("恢复购买", #selector(self.restorePurchases)),
            (String(localized: "查询 Apple 交易"), #selector(self.showTransactionLookup))
        ], to: stackView)

        stackView.addArrangedSubview(self.logTextView)
        NSLayoutConstraint.activate([
            self.logTextView.heightAnchor.constraint(equalToConstant: 240)
        ])

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: self.view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: self.view.leadingAnchor, constant: 16),
            scrollView.trailingAnchor.constraint(equalTo: self.view.trailingAnchor, constant: -16),
            scrollView.bottomAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.bottomAnchor, constant: -12),
            stackView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 12),
            stackView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            stackView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            stackView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor)
        ])

        self.applyLiquidGlassScrollLayout(scrollView)
    }

    private func addSection(title: String, actions: [(String, Selector)], to parent: UIStackView) {
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = STTypography.headline.font(compatibleWith: titleLabel.traitCollection)
        titleLabel.adjustsFontForContentSizeCategory = true
        parent.addArrangedSubview(titleLabel)

        for action in actions {
            let button = UIButton(type: .system)
            button.contentHorizontalAlignment = .left
            button.titleLabel?.font = UIFont.st_preferredFont(ofSize: 15, forTextStyle: .body, weight: .medium)
            button.titleLabel?.adjustsFontForContentSizeCategory = true
            button.setTitle(action.0, for: .normal)
            button.addTarget(self, action: action.1, for: .touchUpInside)
            parent.addArrangedSubview(button)
        }
    }

    private func appendLog(_ message: String) {
        let line = "[\(Self.timeString())] \(message)"
        self.logLines.append(line)
        if self.logLines.count > 120 {
            self.logLines.removeFirst(self.logLines.count - 120)
        }
        self.logTextView.text = self.logLines.joined(separator: "\n")
        let range = NSRange(location: max(self.logTextView.text.count - 1, 0), length: 1)
        self.logTextView.scrollRangeToVisible(range)
    }

    private static func timeString() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: Date())
    }

    private lazy var logTextView: UITextView = {
        let textView = UITextView()
        textView.translatesAutoresizingMaskIntoConstraints = false
        textView.isEditable = false
        textView.font = UIFontMetrics(forTextStyle: .caption1).scaledFont(
            for: .monospacedSystemFont(ofSize: 12, weight: .regular)
        )
        textView.adjustsFontForContentSizeCategory = true
        textView.backgroundColor = UIColor.secondarySystemBackground
        textView.layer.cornerRadius = 8
        return textView
    }()

    private func product(withID id: String) -> STApplePurchaseProduct? {
        self.loadedProducts.first { $0.id == id }
    }
}

extension STApplePurchaseTestViewController: STApplePurchaseLogging {
    func log(_ message: String) {
        self.appendLog("[internal] \(message)")
    }
}

private extension STApplePurchaseTestViewController {
    @objc func showProductIDFetch() {
        let alert = UIAlertController(
            title: String(localized: "从服务器获取商品 ID"),
            message: String(localized: "请输入商品服务的地址。"),
            preferredStyle: .alert
        )
        alert.addTextField {
            $0.placeholder = "https://server.example.com"
            $0.text = self.lastProductServer
            $0.keyboardType = .URL
            $0.autocapitalizationType = .none
            $0.autocorrectionType = .no
        }
        alert.addAction(UIAlertAction(title: String(localized: "获取"), style: .default) { [weak self, weak alert] _ in
            self?.fetchProductIDs(server: alert?.textFields?.first?.text ?? "")
        })
        alert.addAction(UIAlertAction(title: String(localized: "取消"), style: .cancel))
        self.present(alert, animated: true)
    }

    /// 向服务器要商品 ID 列表，再用它向 App Store 请求商品。
    /// 获取失败或列表为空时保留上一次下发的 ID。
    func fetchProductIDs(server: String) {
        guard let baseURL = self.validatedServerURL(server) else { return }
        self.lastProductServer = server.trimmingCharacters(in: .whitespacesAndNewlines)

        Task {
            let session = URLSession(configuration: .ephemeral, delegate: PurchaseLookupDelegate(), delegateQueue: nil)
            defer { session.finishTasksAndInvalidate() }

            do {
                let url = baseURL.appendingPathComponent("api").appendingPathComponent("products")
                let (data, response) = try await session.data(for: URLRequest(url: url, timeoutInterval: 30))
                guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
                    self.appendLog(String(localized: "获取商品 ID 失败"))
                    return
                }

                let ids = try JSONDecoder().decode(PurchaseProductList.self, from: data).products.map(\.id)
                guard !ids.isEmpty else {
                    self.appendLog(String(localized: "服务器未下发任何商品 ID"))
                    return
                }

                self.productIDs = ids
                self.loadedProducts = []
                self.appendLog(String(localized: "服务器下发 \(ids.count) 个商品 ID：\(ids.joined(separator: ", "))"))
                if !Self.isSimulator {
                    self.appendLog(String(localized: "真机已使用内置商品 ID；服务器下发的 ID 若与 App Store Connect 不一致，商品会静默缺失"))
                }
                self.loadProducts()
            } catch {
                self.appendLog(String(localized: "获取商品 ID 失败：\(error.localizedDescription)"))
            }
        }
    }

    /// 校验服务地址：远程必须 HTTPS，仅本机回环地址允许 HTTP。
    func validatedServerURL(_ server: String) -> URL? {
        let server = server.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let components = URLComponents(string: server),
              let host = components.host, !host.isEmpty,
              components.user == nil, components.password == nil,
              components.query == nil, components.fragment == nil,
              let baseURL = components.url else {
            self.appendLog(String(localized: "查询服务地址无效"))
            return nil
        }

        let isLoopback = Self.isLoopbackServer(server)
        guard components.scheme?.lowercased() == "https"
                || (components.scheme?.lowercased() == "http" && isLoopback) else {
            self.appendLog(String(localized: "远程查询服务需要 HTTPS"))
            return nil
        }
        return baseURL
    }

    @objc func loadProducts() {
        let requestedIDs = self.productIDs
        guard !requestedIDs.isEmpty else {
            self.appendLog(String(localized: "请先从服务器获取商品 ID"))
            return
        }
        Task {
            do {
                let products = try await self.manager.loadProducts(productIDs: requestedIDs)
                self.loadedProducts = products
                self.appendLog("加载商品成功，共 \(products.count) 个：\(products.map { "\($0.id)(\($0.displayPrice))" }.joined(separator: ", "))")
                if products.count < requestedIDs.count {
                    let returnedIDs = Set(products.map(\.id))
                    let missingIDs = requestedIDs.filter { !returnedIDs.contains($0) }
                    STLog("以下商品 ID 未被 Product.products(for:) 返回（无报错，静默缺失）: \(missingIDs.joined(separator: ", "))")
                    self.appendLog("以下商品 ID 未被 Product.products(for:) 返回（无报错，静默缺失）: \(missingIDs.joined(separator: ", "))")
                }
            } catch {
                STLog("加载商品失败: \(error.localizedDescription)，详情: \(String(describing: error))")
                self.appendLog("加载商品失败: \(error.localizedDescription)，详情: \(String(describing: error))")
            }
        }
    }

    @objc func purchaseConsumable() {
        let ids = self.productIDs
        guard let firstID = ids.first else {
            self.appendLog(String(localized: "请先从服务器获取商品 ID"))
            return
        }
        guard ids.count > 1 else {
            self.purchase(productID: firstID)
            return
        }

        // 服务器下发了多个商品时，让测试者选择要购买的那个。
        let alert = UIAlertController(title: String(localized: "选择要购买的商品"), message: nil, preferredStyle: .alert)
        for id in ids {
            alert.addAction(UIAlertAction(title: id, style: .default) { [weak self] _ in
                self?.purchase(productID: id)
            })
        }
        alert.addAction(UIAlertAction(title: String(localized: "取消"), style: .cancel))
        self.present(alert, animated: true)
    }

    func purchase(productID: String) {
        Task {
            do {
                let product = try await self.resolveProduct(productID: productID)
                let result = try await self.manager.purchase(product)
                switch result {
                case .success(let transaction):
                    self.appendLog("购买成功: productID=\(transaction.productID), transactionID=\(transaction.id)")
                case .userCancelled:
                    self.appendLog("用户取消了购买")
                case .pending:
                    self.appendLog("购买正在等待处理（如 Ask to Buy）")
                }
            } catch {
                self.appendLog("购买失败: \(error.localizedDescription)")
            }
        }
    }

    /// 避免购买流程依赖"必须先点加载"这个隐性前提。
    func resolveProduct(productID: String) async throws -> STApplePurchaseProduct {
        if let cached = self.product(withID: productID) {
            return cached
        }
        let products = try await self.manager.loadProducts(productIDs: [productID])
        for product in products where self.product(withID: product.id) == nil {
            self.loadedProducts.append(product)
        }
        guard let product = products.first else {
            throw STApplePurchaseError.productNotFound
        }
        return product
    }

    @objc func showTransactionLookup() {
        let isDeviceLoopback = !Self.isSimulator && Self.isLoopbackServer(self.lastProductServer)
        let alert = UIAlertController(
            title: String(localized: "查询 Apple 交易"),
            message: isDeviceLoopback
                ? String(localized: "真机无法访问 127.0.0.1:5000。请把它暴露成 HTTPS 地址后填入下方地址框，查询时会自动获取令牌；或在浏览器打开 http://127.0.0.1:5000/ 查询。")
                : String(localized: "请输入交易号；服务地址和管理员令牌会自动从服务器获取，也可手动修改。"),
            preferredStyle: .alert
        )
        alert.addTextField {
            $0.placeholder = "https://server.example.com"
            $0.text = self.lastProductServer
            $0.keyboardType = .URL
            $0.autocapitalizationType = .none
            $0.autocorrectionType = .no
        }
        alert.addTextField {
            $0.placeholder = String(localized: "管理员令牌")
            $0.isSecureTextEntry = true
        }
        alert.addTextField {
            $0.placeholder = String(localized: "交易号")
            $0.keyboardType = .numberPad
        }

        for environment in ["Sandbox", "Production"] {
            alert.addAction(UIAlertAction(title: environment, style: .default) { [weak self, weak alert] _ in
                guard let fields = alert?.textFields, fields.count == 3 else { return }
                self?.lookupWithFetchedTokenIfNeeded(
                    server: fields[0].text ?? "",
                    token: fields[1].text ?? "",
                    tokenField: fields[1],
                    transactionID: fields[2].text ?? "",
                    environment: environment
                )
            })
        }
        alert.addAction(UIAlertAction(title: String(localized: "取消"), style: .cancel))
        self.present(alert, animated: true)
        if !isDeviceLoopback {
            self.fillLookupConfig(into: alert, server: self.lastProductServer)
        }
    }

    /// 从服务器获取查询服务地址和管理员令牌。
    func fetchLookupConfig(baseURL: URL) async throws -> PurchaseLookupConfig {
        let session = URLSession(configuration: .ephemeral, delegate: PurchaseLookupDelegate(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }

        let url = baseURL.appendingPathComponent("api").appendingPathComponent("lookup")
            .appendingPathComponent("config")
        let (data, response) = try await session.data(for: URLRequest(url: url, timeoutInterval: 30))
        guard let response = response as? HTTPURLResponse else {
            throw PurchaseLookupConfigError.invalidResponse
        }
        guard (200..<300).contains(response.statusCode) else {
            throw PurchaseLookupConfigError.httpStatus(response.statusCode)
        }
        return try JSONDecoder().decode(PurchaseLookupConfig.self, from: data)
    }

    /// 从服务器获取查询服务地址和管理员令牌，自动填入「查询 Apple 交易」弹窗。
    func fillLookupConfig(into alert: UIAlertController, server: String) {
        guard let baseURL = self.validatedServerURL(server) else { return }

        Task {
            do {
                let config = try await self.fetchLookupConfig(baseURL: baseURL)
                guard let fields = alert.textFields, fields.count == 3 else { return }
                if !config.server.isEmpty {
                    fields[0].text = config.server
                    self.lastProductServer = config.server
                }
                if fields[1].text?.isEmpty ?? true {
                    fields[1].text = config.token
                }
            } catch {
                self.appendLog(String(localized: "获取管理员令牌失败：\(error.localizedDescription)"))
            }
        }
    }

    /// 令牌为空时先从弹窗里填写的地址获取并填入，再继续查询。
    func lookupWithFetchedTokenIfNeeded(server: String, token: String, tokenField: UITextField, transactionID: String, environment: String) {
        let trimmedToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedToken.isEmpty else {
            self.lookupTransaction(server: server, token: trimmedToken, transactionID: transactionID, environment: environment)
            return
        }
        guard let baseURL = self.validatedServerURL(server) else { return }

        Task {
            do {
                let config = try await self.fetchLookupConfig(baseURL: baseURL)
                tokenField.text = config.token
                self.lookupTransaction(server: server, token: config.token, transactionID: transactionID, environment: environment)
            } catch {
                self.appendLog(String(localized: "获取管理员令牌失败：\(error.localizedDescription)"))
            }
        }
    }

    func lookupTransaction(server: String, token: String, transactionID: String, environment: String) {
        let token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let transactionID = transactionID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let baseURL = self.validatedServerURL(server) else { return }
        self.lastProductServer = server.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !token.isEmpty, transactionID.range(of: "^[0-9]{1,64}$", options: .regularExpression) != nil else {
            self.appendLog(String(localized: "请输入管理员令牌和有效的数字交易号"))
            return
        }

        Task {
            let session = URLSession(configuration: .ephemeral, delegate: PurchaseLookupDelegate(), delegateQueue: nil)
            defer { session.finishTasksAndInvalidate() }

            do {
                let url = baseURL.appendingPathComponent("api").appendingPathComponent("orders")
                    .appendingPathComponent("lookup")
                var request = URLRequest(url: url, timeoutInterval: 30)
                request.httpMethod = "POST"
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                request.httpBody = try JSONEncoder().encode([
                    "kind": "transaction",
                    "id": transactionID,
                    "environment": environment
                ])

                self.appendLog(String(localized: "正在查询 \(environment) 交易…"))
                let (data, response) = try await session.data(for: request)
                guard let response = response as? HTTPURLResponse else {
                    self.appendLog(String(localized: "查询服务响应无效"))
                    return
                }

                guard (200..<300).contains(response.statusCode) else {
                    let failure = try? JSONDecoder().decode(PurchaseLookupFailure.self, from: data)
                    self.appendLog(failure?.error ?? String(localized: "查询失败（HTTP \(response.statusCode)）"))
                    return
                }

                let result = try JSONDecoder().decode(PurchaseLookupResult.self, from: data)
                for transaction in result.transactions {
                    self.appendLog(String(localized: "查询成功（\(result.environment)）：交易号 \(transaction.transactionId)，商品 \(transaction.productId)"))
                }
            } catch {
                self.appendLog(String(localized: "查询失败：\(error.localizedDescription)"))
            }
        }
    }

    @objc func restorePurchases() {
        Task {
            do {
                let transactions = try await self.manager.restorePurchases()
                self.appendLog("恢复购买完成，当前拥有 \(transactions.count) 笔有效交易：\(transactions.map { $0.productID }.joined(separator: ", "))")
            } catch {
                self.appendLog("恢复购买失败: \(error.localizedDescription)")
            }
        }
    }
}

private struct PurchaseLookupResult: Decodable {
    struct Transaction: Decodable {
        let transactionId: String
        let productId: String
    }

    let environment: String
    let transactions: [Transaction]
}

private struct PurchaseProductList: Decodable {
    struct Product: Decodable {
        let id: String
    }

    let products: [Product]
}

private struct PurchaseLookupConfig: Decodable {
    let server: String
    let token: String
}

private enum PurchaseLookupConfigError: LocalizedError {
    case invalidResponse
    case httpStatus(Int)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return String(localized: "响应无效")
        case .httpStatus(let code):
            return String(localized: "HTTP \(code)")
        }
    }
}

private struct PurchaseLookupFailure: Decodable {
    let error: String
}

private final class PurchaseLookupDelegate: NSObject, URLSessionTaskDelegate {
    // Keep administrator credentials on the explicitly configured endpoint.
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
