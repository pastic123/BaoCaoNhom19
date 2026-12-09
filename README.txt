DỰ ÁN: DEVSECOPS CI/CD - NHÓM 19 (bản v3)
=========================================

1. MỤC ĐÍCH
Pipeline tự động: checkout -> unit test -> Gitleaks -> Semgrep -> Docker build
-> Trivy (filesystem + image) -> push candidate image (GHCR)
-> deploy staging (Kubernetes) -> OWASP ZAP (DAST) -> promote tag latest.
Mọi công cụ và chính sách được cấu hình trong repository.

2. CẤU TRÚC THƯ MỤC
  app/app.py, app/requirements*.txt   Ứng dụng Flask mẫu (/, /health, /version)
  tests/test_app.py, pytest.ini       Unit test
  Dockerfile, docker-compose.yml      Đóng gói và chạy bằng Docker
  k8s/                                namespace, deployment, service (namespace devsecops)
  scripts/                            local-ci, security_gate, dast-zap, deploy/rollback
  .github/workflows/devsecops.yml     Pipeline CI/CD
  .github/dependabot.yml              Cập nhật dependency hằng tuần

3. YÊU CẦU MÁY
- Windows 10/11 (nên dùng WSL2) hoặc Ubuntu 22.04+.
- Git, Python 3.12+, Docker Desktop/Docker Engine.
- kubectl và một cluster Kubernetes local: bật Kubernetes trong Docker Desktop
  (Settings > Kubernetes > Enable) hoặc dùng kind.
- Tài khoản GitHub và repository.
- RAM khuyến nghị 8 GB trở lên nếu chạy Kubernetes và ZAP cùng lúc.

4. CHẠY ỨNG DỤNG TRƯỚC
  python -m venv .venv
  Windows PowerShell:  .venv\Scripts\Activate.ps1
  Linux/macOS/WSL:     source .venv/bin/activate
  pip install -r app/requirements-dev.txt
  python app/app.py        (mặc định lắng nghe 127.0.0.1:5000; đổi bằng biến HOST/PORT)
Mở http://127.0.0.1:5000 và http://127.0.0.1:5000/health
Chạy unit test:  python -m pytest -q

5. CHẠY BẰNG DOCKER
  docker compose up --build -d
  docker compose ps
  curl http://localhost:5000/health
  docker compose down
(Compose chỉ publish cổng ra 127.0.0.1, container chạy read-only, bỏ mọi capability.)

6. CHẠY KIỂM THỬ BẢO MẬT LOCAL
  bash scripts/local-ci.sh
Script chạy: pytest, Gitleaks, Semgrep, docker build, Trivy fs + image, rồi Security Gate.
Báo cáo JSON nằm trong reports/. Nếu thư mục không có .git, Gitleaks tự dùng --no-git.
Trên Windows hãy chạy script .sh trong WSL2/Ubuntu.
local-ci.sh không chạy DAST. Chạy DAST riêng:
  docker compose up --build -d
  bash scripts/dast-zap.sh http://127.0.0.1:5000
(ZAP chạy với --network host nên dùng 127.0.0.1; trên Docker Desktop Windows/macOS
host network có thể khác, khi đó dùng WSL2 hoặc chạy qua Kubernetes như mục 7.)
Exit code của dast-zap.sh: 0/2 = đạt (sạch hoặc chỉ cảnh báo); 1 hoặc 3 = thất bại.

7. KUBERNETES LOCAL (DOCKER DESKTOP)
  kubectl config use-context docker-desktop
  docker build --build-arg APP_VERSION=local -t devsecops-demo:local .
  kubectl apply -f k8s/namespace.yaml
  kubectl apply -f k8s/                       (gồm cả namespace devsecops)
  kubectl -n devsecops rollout status deployment/devsecops-web
  kubectl -n devsecops port-forward svc/devsecops-web 8080:80
Truy cập http://127.0.0.1:8080
  kubectl -n devsecops get pods,svc
Rollback:  bash scripts/rollback-k8s.sh
Xóa:       kubectl delete -f k8s/
Lưu ý: deployment có imagePullSecrets "ghcr-pull" (tùy chọn). Nếu secret không tồn tại,
Kubernetes vẫn chạy bình thường với image public/local.

8. CẤU HÌNH GITHUB ACTIONS
- Tạo repository, push toàn bộ mã nguồn lên nhánh main.
- Settings > Actions > General: cho phép GitHub Actions.
- Workflow tự khai báo permissions tối thiểu theo từng job (packages: write chỉ ở
  candidate_image và publish_release).
- Tạo GitHub Environment tên staging (có thể bật required reviewers).
- Job deploy_staging và dast chạy trên self-hosted runner. Runner cần: Docker, kubectl,
  curl và kubeconfig trỏ đúng cluster staging. Đây là hạ tầng bắt buộc, không tự có.
- Không cho self-hosted runner chạy PR từ fork/không tin cậy: các job này chỉ chạy khi
  push/dispatch trên main, không chạy với pull_request.
- Image GHCR: mặc định package mới là private.
    Cách 1: đặt package ở chế độ public để cluster pull được.
    Cách 2 (giữ private): tạo secrets GHCR_USER (tên GitHub) và GHCR_PULL_TOKEN
    (PAT chỉ có quyền read:packages). Workflow sẽ tự tạo imagePullSecret ghcr-pull.
- Image ZAP được pin ở biến ZAP_IMAGE đầu file workflow (mặc định
  ghcr.io/zaproxy/zaproxy:2.16.0). Hãy kiểm tra tag còn tồn tại trước khi chạy lần đầu.
- Mở tab Actions để xem từng job; tải artifact security-reports, zap-dast-report.

9. LUỒNG PIPELINE
Thứ tự job: test -> security -> candidate_image -> deploy_staging -> dast -> publish_release.
- security: Gitleaks, Semgrep, docker build, Trivy fs, Trivy image, rồi SECURITY GATE
  (scripts/security_gate.py đọc các báo cáo; có secret, finding Semgrep ERROR/WARNING hoặc
  lỗ hổng HIGH/CRITICAL thì job FAIL, không lưu/đẩy image). Báo cáo vẫn được upload khi FAIL.
- candidate_image: tải đúng image đã quét, tag theo commit SHA và push lên GHCR
  (không build lại nên không có sai khác giữa image đã quét và image được deploy).
- deploy_staging: apply namespace/manifest, đổi tag image, chờ rollout; lỗi thì tự rollback.
- dast: ZAP baseline qua kubectl port-forward. Thất bại (exit 1/3) hoặc staging không sẵn
  sàng thì dừng, KHÔNG promote latest. Cảnh báo (exit 2) được chấp nhận.
- publish_release: gán tag latest cho image đã qua DAST.
Chính sách có thể tạo false positive/false negative. Cần review finding và hiệu chỉnh
rule; không xem kết quả scanner là bảo đảm tuyệt đối.

10. KẾT QUẢ VÀ BÁO CÁO
Không điền số liệu giả. Nhóm cần chạy pipeline nhiều lần và ghi:
- Thời gian pipeline và thời gian commit -> deploy.
- Tần suất deploy, tỷ lệ deploy thành công.
- Số finding theo severity.
- False positive/false negative so với danh sách lỗi đã biết.
Lưu artifact/report và chụp màn hình GitHub Actions, ZAP, kubectl.
Juice Shop không được đóng gói trong bộ mã này. Nếu đề cương yêu cầu, cài riêng trong lab
cô lập và chỉ quét hệ thống được cấp phép.

11. KHÔI PHỤC SỰ CỐ
- Docker: docker compose logs -f web
- K8s: kubectl -n devsecops describe pod; kubectl -n devsecops logs deployment/devsecops-web
- ImagePullBackOff: package GHCR đang private -> xem mục 8 (public hoặc GHCR_PULL_TOKEN).
- Rollback: bash scripts/rollback-k8s.sh
- Dừng local: docker compose down

12. GIỚI HẠN
Đây là bộ demo học tập, chưa phải nền tảng production-ready. Chưa có quản lý secret tập
trung, ký image, SBOM bắt buộc, admission control, RBAC chi tiết, NetworkPolicy, TLS/Ingress,
nhiều môi trường và quan sát tập trung. Cần bổ sung trước khi dùng cho hệ thống thật.
Trước khi push, chạy bash scripts/pin-actions.sh để pin action theo commit SHA.

CẬP NHẬT V3: bổ sung app, test, compose, dependabot, namespace, .gitignore/.dockerignore;
build một lần và push đúng image đã quét; Gitleaks xử lý safe.directory; DAST fail khi staging không sẵn sàng hoặc ZAP FAIL/lỗi, pin
image ZAP; hỗ trợ imagePullSecret cho GHCR private; thêm seccomp RuntimeDefault và tắt
automount service account token; thêm concurrency và timeout cho job.

CẬP NHẬT V4: thêm Security Gate (scripts/security_gate.py) vào local-ci, run.bat, run_all.bat
và workflow; thêm .gitleaks.toml (bỏ qua .venv/reports/image); bỏ Minikube, dùng Kubernetes của Docker Desktop.
