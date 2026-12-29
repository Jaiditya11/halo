import SwiftUI

/// The typed parts of the profile.
struct ProfileFields: View {
    @Binding var profile: WorkflowProfile

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            ProfileSection(title: "Contact and links") {
                field("Name", $profile.name)
                field("Email", $profile.email)
                field("Phone", $profile.phone)
                field("Location", $profile.location)
                ForEach($profile.links) { $link in
                    HStack(spacing: 8) {
                        input("Label", $link.label).frame(width: 140)
                        input("https://", $link.url)
                        remove("Remove link") { profile.links.removeAll { $0.id == link.id } }
                    }
                }
                add("Add link") { profile.links.append(.init()) }
            }
            ProfileSection(title: "What you're looking for", help: "Used to find and judge jobs.") {
                field("Roles", $profile.targetRoles)
                field("Locations", $profile.targetLocations)
                field("Experience", $profile.experience)
                field("Always skip", $profile.hardSkips)
            }
            ProfileSection(title: "Work history") {
                ForEach($profile.work) { $work in
                    VStack(spacing: 8) {
                        HStack(spacing: 8) {
                            input("Company", $work.company)
                            input("Title", $work.title)
                            remove("Remove role") { profile.work.removeAll { $0.id == work.id } }
                        }
                        HStack(spacing: 8) {
                            input("Start", $work.start)
                            input("End", $work.end).disabled(work.isCurrent)
                            input("Location", $work.location)
                            Toggle("Current", isOn: $work.isCurrent).font(.system(size: 12))
                        }
                    }
                    Divider().opacity(0.35)
                }
                add("Add role") { profile.work.append(.init()) }
            }
            ProfileSection(title: "Standard answers", help: "Questions forms always ask: salary, notice period, work authorisation.") {
                ForEach($profile.answers) { $answer in
                    HStack(spacing: 8) {
                        input("Question", $answer.field).frame(width: 180)
                        input("Answer", $answer.answer)
                        remove("Remove answer") { profile.answers.removeAll { $0.id == answer.id } }
                    }
                }
                add("Add answer") { profile.answers.append(.init()) }
            }
            ProfileSection(title: "Stories and facts", help: "Agents may only use what's true here. Write it in your own words.") {
                editor("Stories and facts", $profile.facts, height: 160)
            }
            ProfileSection(title: "Writing style and sign-off") {
                editor("Writing style", $profile.writingStyle, height: 72)
                Text("Sign-off").font(.system(size: 11)).foregroundStyle(.secondary)
                editor("Sign-off", $profile.signOff, height: 56)
            }
        }
    }

    private func input(_ placeholder: String, _ text: Binding<String>) -> some View {
        TextField(placeholder, text: text)
            .textFieldStyle(.roundedBorder)
            .font(.system(size: 12.5))
            .accessibilityLabel(placeholder)
    }

    private func field(_ label: String, _ text: Binding<String>) -> some View {
        HStack(spacing: 8) {
            Text(label).font(.system(size: 12.5)).frame(width: 100, alignment: .leading)
            input(label, text)
        }
    }

    private func editor(_ label: String, _ text: Binding<String>, height: CGFloat) -> some View {
        TextEditor(text: text)
            .font(.system(size: 12.5))
            .scrollContentBackground(.hidden)
            .padding(8)
            .frame(height: height)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.codeBackground))
            .accessibilityLabel(label)
    }

    private func add(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action).buttonStyle(SecondaryButtonStyle())
    }

    private func remove(_ label: String, action: @escaping () -> Void) -> some View {
        IconButton(systemName: "minus.circle", help: label, action: action).accessibilityLabel(label)
    }
}
