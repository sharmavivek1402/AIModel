//
//  CameraVC.swift
//  AIFeature
//
//  Created by Vivek_Ios on 24/04/26.
//

import UIKit
import AVFoundation
import Vision
import CoreML

class CameraVC: UIViewController, AVCaptureVideoDataOutputSampleBufferDelegate {

    @IBOutlet weak var detectionLabel: UILabel!

    private let captureSession = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "camera.session.queue", qos: .userInitiated)
    private var previewLayer: AVCaptureVideoPreviewLayer!
    private var visionRequest: VNCoreMLRequest?
    private var isProcessingFrame = false

    override func viewDidLoad() {
        super.viewDidLoad()

        configureModel()
        setupCamera()
    }

    private func configureModel() {
        guard let modelURL = Bundle.main.url(forResource: "YOLOv3", withExtension: "mlmodelc") ??
                Bundle.main.url(forResource: "YOLOv3", withExtension: "mlpackage") else {
            detectionLabel.text = "Add YOLOv3.mlmodel to the Xcode target."
            return
        }

        do {
            let mlModel = try MLModel(contentsOf: modelURL)
            let visionModel = try VNCoreMLModel(for: mlModel)
            visionRequest = VNCoreMLRequest(model: visionModel) { [weak self] request, error in
                self?.handleDetectionResults(request: request, error: error)
            }
            visionRequest?.imageCropAndScaleOption = .scaleFill
            detectionLabel.text = "YOLOv3 model loaded"
        } catch {
            detectionLabel.text = "YOLOv3 load failed: \(error.localizedDescription)"
        }
    }

    private func setupCamera() {
        captureSession.sessionPreset = .photo

        guard let captureDevice = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: captureDevice) else {
            detectionLabel.text = "Unable to access camera"
            return
        }

        captureSession.addInput(input)

        let output = AVCaptureVideoDataOutput()
        output.setSampleBufferDelegate(self, queue: DispatchQueue(label: "videoQueue"))
        captureSession.addOutput(output)

        previewLayer = AVCaptureVideoPreviewLayer(session: captureSession)
        previewLayer.frame = view.frame
        view.layer.addSublayer(previewLayer)

        sessionQueue.async { [weak self] in
            guard let self else { return }
            captureSession.startRunning()
        }
    }

    private func handleDetectionResults(request: VNRequest, error: Error?) {
        if let error {
            DispatchQueue.main.async { [weak self] in
                self?.detectionLabel.text = "Detection failed: \(error.localizedDescription)"
            }
            return
        }

        let topLabel = (request.results as? [VNRecognizedObjectObservation])?
            .first?
            .labels
            .first?
            .identifier ?? "No object"

        DispatchQueue.main.async { [weak self] in
            self?.detectionLabel.text = "Detected: \(topLabel)"
        }
    }

    // Delegate method: frame capture
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard !isProcessingFrame else { return }
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer),
              let visionRequest else { return }

        isProcessingFrame = true
        defer { isProcessingFrame = false }

        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:])

        do {
            try handler.perform([visionRequest])
        } catch {
            DispatchQueue.main.async { [weak self] in
                self?.detectionLabel.text = "Request failed: \(error.localizedDescription)"
            }
        }
    }
}
