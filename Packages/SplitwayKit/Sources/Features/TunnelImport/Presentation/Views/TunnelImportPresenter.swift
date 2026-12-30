import SwiftUI
import TunnelImport

struct TunnelImportPresenter: ViewModifier {
    @Bindable var model: TunnelImportModel

    func body(content: Content) -> some View {
        let format = model.pickerFormat
        content
            .fileImporter(
                isPresented: $model.isPickingFiles,
                allowedContentTypes: ImportableFileTypes.allowedTypes(for: format),
                allowsMultipleSelection: true
            ) { result in
                guard case .success(let files) = result else { return }
                Task.immediate { await model.importFiles(files, format: format) }
            }
            .sheet(item: $model.preview) { preview in
                NavigationStack {
                    ImportPreviewView(model: preview)
                }
            }
            .alert(
                model.alert?.title ?? Text(verbatim: ""),
                isPresented: isShowingAlert,
                presenting: model.alert
            ) { _ in
                Button(role: .cancel) {
                    model.dismissAlert()
                } label: {
                    Text("OK", bundle: .module)
                }
            } message: { alert in
                alert.message
            }
    }

    private var isShowingAlert: Binding<Bool> {
        Binding {
            model.alert != nil
        } set: { isPresented in
            if !isPresented {
                model.dismissAlert()
            }
        }
    }
}
