import SwiftUI

/// Účet FastShare: prihlásenie, stav a skúška prehrávania.
struct FastShareView: View {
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
            if let account = addons.fastShare {
                overview(account)
            } else {
                form
            }
        }
        .navigationTitle("FastShare")
        .task(id: addons.fastShare) {
            status = nil
            trial = nil
            guard addons.fastShare != nil else { return }
            let s = await addons.checkFastShare()
            if !Task.isCancelled { status = s }
        }
        .alert("Odhlásiť sa z FastShare?", isPresented: $asksToSignOut) {
            Button("Odhlásiť sa", role: .destructive) { addons.setFastShare(nil) }
            Button("Zrušiť", role: .cancel) {}
        } message: {
            Text("Odhlásia sa aj vaše ostatné zariadenia s touto appkou.")
        }
    }

    // MARK: Prihlásenie

    @ViewBuilder private var form: some View {
        Section("Prihlásenie") {
            TextField("Prihlasovacie meno", text: $name)
                .textContentType(.username)
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .autocorrectionDisabled()
            SecureField("Heslo", text: $password)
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
            note("Treba vlastný účet na fastshare.cz s neobmedzeným sťahovaním alebo kreditom. Súbory z neho sa potom ukážu medzi ostatnými zdrojmi.")
            note("Prihlásenie sa ukladá v appke a vo vašom iCloude, odkiaľ ho prevezmú vaše ostatné zariadenia. Zvoľte si heslo, ktoré nepoužívate nikde inde.")
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary)
    }

    private var canSignIn: Bool { !signingIn && !name.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty }

    private func signIn() {
        let account = FastShareAccount(login: name.trimmingCharacters(in: .whitespaces), password: password)
        signingIn = true
        problem = nil
        Task {
            do {
                _ = try await FastShare.login(account)
                addons.setFastShare(account)
                name = ""
                password = ""
            } catch {
                problem = (error as? FastShare.Problem ?? .unavailable("neodpovedá")).sentence
            }
            signingIn = false
        }
    }

    // MARK: Prihlásený účet

    @ViewBuilder private func overview(_ account: FastShareAccount) -> some View {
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
            note(FastShare.savedCredit?.unlimited == false
                 ? "Stiahne kúsok filmu Matrix. Z kreditu sa pritom môže odrátať veľkosť celého súboru, vyberie sa preto malý."
                 : "Stiahne kúsok filmu Matrix, aby bolo jasné, či účet dovolí aj prehrávať.")
        }
    }

    private func test() {
        testing = true
        trial = nil
        Task {
            trial = await FastShare.tryPlayback()
            testing = false
        }
    }
}
