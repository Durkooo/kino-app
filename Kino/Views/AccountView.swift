import SwiftUI

/// Účet na zdroj zabudovaný v Kine: prihlásenie, stav a skúška prehrávania.
struct AccountView: View {
    let source: BuiltInSource

    @EnvironmentObject private var addons: AddonStore
    @State private var name = ""
    @State private var password = ""
    @State private var signingIn = false
    @State private var problem: String?
    @State private var status: AddonStatus?
    @State private var testing = false
    @State private var trial: AddonStatus?
    @State private var asksToSignOut = false

    var body: some View {
        List {
            if let account = addons.accounts[source] {
                overview(account)
            } else {
                form
            }
        }
        .navigationTitle(source.name)
        .task(id: addons.accounts[source]) {
            status = nil
            trial = nil
            guard addons.accounts[source] != nil else { return }
            let s = await addons.check(source)
            if !Task.isCancelled { status = s }
        }
        .alert("Odhlásiť \(source.name)?", isPresented: $asksToSignOut) {
            Button("Odhlásiť sa", role: .destructive) { addons.setAccount(nil, for: source) }
            Button("Zrušiť", role: .cancel) {}
        } message: {
            Text("Odhlásia sa aj vaše ostatné zariadenia s touto appkou.")
        }
    }

    // MARK: Prihlásenie

    @ViewBuilder private var form: some View {
        Section("Prihlásenie") {
            TextField(nameLabel, text: $name)
                .textContentType(.username)
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .autocorrectionDisabled()
            SecureField(source == .sosac ? "Heslo na Streamuj.tv" : "Heslo", text: $password)
                .textContentType(.password)
                .onSubmit { if canSignIn { signIn() } }
            Button(signingIn ? "Prihlasujem…" : "Prihlásiť sa") { signIn() }
                .disabled(!canSignIn)
            if let problem { StatusLine(AddonStatus(level: .problem, text: problem)) }
        }
        Section {
            #if os(tvOS)
            note("Najľahšie sa prihlásite na iPhone, Apple TV si účet prevezme cez iCloud.")
            #endif
            switch source {
            case .webshare:
                note("Treba vlastný účet na webshare.cz s VIP. Kino potom hľadá na Webshare samo a nepotrebuje naň žiadny addon.")
                fingerprintNote
            case .sosac:
                note("Filmy zo Sosáča sú uložené na Streamuj.tv. Treba preto účet na streamuj.tv s premium, ten istý ako v addone Sosáča. Účet na sosac.tv netreba.")
                fingerprintNote
            case .fastShare:
                note("Treba vlastný účet na fastshare.cz s neobmedzeným sťahovaním alebo kreditom. Súbory z neho sa potom ukážu medzi ostatnými zdrojmi.")
                note("Prihlásenie sa ukladá v appke a vo vašom iCloude, odkiaľ ho prevezmú vaše ostatné zariadenia. Zvoľte si heslo, ktoré nepoužívate nikde inde.")
            }
        }
    }

    private var nameLabel: String {
        switch source {
        case .webshare: return "Prihlasovacie meno alebo e-mail"
        case .sosac: return "Prihlasovacie meno na Streamuj.tv"
        case .fastShare: return "Prihlasovacie meno"
        }
    }

    private var fingerprintNote: some View {
        note("Heslo sa neukladá. Kino si nechá len jeho odtlačok v appke a vo vašom iCloude, odkiaľ ho prevezmú vaše ostatné zariadenia. Prihlásiť sa treba znova až po zmene hesla.")
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary)
    }

    private var canSignIn: Bool { !signingIn && !name.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty }

    private func signIn() {
        signingIn = true
        problem = nil
        Task {
            do {
                let account = try await source.service.account(name: name.trimmingCharacters(in: .whitespaces), password: password)
                _ = try await source.service.login(account)
                addons.setAccount(account, for: source)
                name = ""
                password = ""
            } catch {
                problem = SourceProblem(error).sentence
            }
            signingIn = false
        }
    }

    // MARK: Prihlásený účet

    @ViewBuilder private func overview(_ account: SourceAccount) -> some View {
        Section("Účet") {
            VStack(alignment: .leading, spacing: 4) {
                Text(account.login).font(.headline)
                StatusLine(status)
            }
            Button("Odhlásiť sa", role: .destructive) { asksToSignOut = true }
        }
        Section("Skúška") {
            Button(testing ? "Skúšam…" : "Vyskúšať prehrávanie") { test() }
                .disabled(testing)
            if let trial { StatusLine(trial) }
            note(source.savedCredit?.unlimited == false
                 ? "Stiahne kúsok filmu Matrix. Z kreditu sa pritom môže odrátať veľkosť celého súboru, vyberie sa preto malý."
                 : "Stiahne kúsok filmu Matrix, aby bolo jasné, či účet dovolí aj prehrávať.")
        }
    }

    private func test() {
        testing = true
        trial = nil
        Task {
            trial = await source.tryPlayback()
            testing = false
        }
    }
}
