# ProcessDesignKit — Thư viện Công nghệ FreePDK45 (45nm)

## 1. Nguồn gốc Repository
Thư mục này chứa bộ thư viện công nghệ **FreePDK45 (CMOS 45nm)** kết hợp thư viện tế bào chuẩn **NanGate Open Cell Library**, được lấy từ dự án mã nguồn mở:
- Nguồn gốc: [mflowgen/freepdk-45nm](https://github.com/mflowgen/freepdk-45nm)

Bản trong repo này đã được **tinh gọn lại chỉ giữ phần thiết kế vi mạch số (Digital ASIC Flow)** (lược bỏ các file thừa của Synopsys, Analog SPICE và file PDF nặng) và đã có sẵn chỉnh sửa `MANUFACTURINGGRID 0.0025` trong `rtk-tech.lef` để khớp với các khối **SRAM Macro tạo từ OpenRAM** ở thư mục `tiny_npu_sram_macro/`.

---

## 2. Mục đích sử dụng
Cung cấp đầy đủ dữ liệu chuẩn 45nm để thực hiện trọn vẹn quy trình từ **RTL → Tổng hợp mạch (Synthesis) → Mô phỏng mức cổng (Gate-Level Simulation) → Thiết kế vật lý (Place & Route)**:
- Hỗ trợ trực tiếp bộ công cụ **Cadence** (Genus, Xcelium, Innovus).
- Dùng được với **ModelSim / QuestaSim**, **Yosys + Icarus Verilog** (mã nguồn mở miễn phí), và **Vivado Simulator (`xsim`)** để chạy mô phỏng Gate-Level Simulation *(lưu ý: Vivado Synthesis chỉ tổng hợp cho FPGA nên không dùng `.lib` ASIC; nếu không có Cadence Genus có thể dùng Yosys đọc thẳng `stdcells.lib`)*.

---

## 3. Giới thiệu các đuôi file có trong thư mục

### Bộ 3 file cốt lõi (liên quan mật thiết với nhau)
Ba loại file **`.lib`**, **`.v`** và **`.lef`** là nền tảng của toàn bộ luồng thiết kế số. Chúng **không tách rời mà liên quan mật thiết với nhau** vì cùng mô tả **cùng một bộ Standard Cell (AND, OR, DFF, MUX...)** dưới 3 góc nhìn khác nhau (tên cell và tên chân phải khớp hoàn toàn giữa cả 3 file):

1. **`.lib` (Liberty Timing & Power Library)** — `stdcells.lib`, `stdcells-wc.lib`, `stdcells-bc.lib`
   - **Để làm gì:** Mô tả chức năng, độ trễ (delay), thời gian setup/hold và công suất tiêu thụ của từng cổng logic ở 3 điều kiện hoạt động:
     - `stdcells.lib` (*Typical* — TT, 1.10V, 25°C): dùng chạy tổng hợp điển hình.
     - `stdcells-wc.lib` (*Worst-case / Slow* — SS, 0.95V, 125°C): kiểm tra **Setup timing**.
     - `stdcells-bc.lib` (*Best-case / Fast* — FF, 1.25V, 0°C): kiểm tra **Hold timing**.
   - **Dùng ở bước:** Tổng hợp mạch (Cadence Genus, Yosys) và Phân tích thời gian tĩnh (STA).
   - **Liên hệ:** Công cụ tổng hợp đọc `.lib` để ánh xạ RTL thành danh sách các cổng (Gate-Level Netlist) và xuất ra file độ trễ `.sdf`.

2. **`.v` (Verilog Standard Cell Model)** — `stdcells.v`
   - **Để làm gì:** Mô tả hành vi logic và khối kiểm tra timing (`specify`) của từng cổng logic bằng Verilog-2001 chuẩn.
   - **Dùng ở bước:** **Gate-Level Simulation (GLS)** trên Xcelium, ModelSim/QuestaSim, Icarus Verilog hoặc Vivado `xsim`.
   - **Liên hệ:** Netlist sinh ra từ `.lib` chỉ gọi tên các cổng (ví dụ `NAND2_X1`, `DFF_X1`). Trình mô phỏng bắt buộc phải nạp `stdcells.v` (và `.sdf` nếu mô phỏng có timing) để hiểu các cổng đó hoạt động thế nào.

3. **`.lef` (Library Exchange Format)** — `rtk-tech.lef`, `stdcells.lef`
   - **Để làm gì:**
     - `rtk-tech.lef`: Mô tả các lớp kim loại (metal layers), via và quy tắc đi dây của công nghệ 45nm.
     - `stdcells.lef`: Mô tả kích thước hình chữ nhật (chiều rộng/cao) và tọa độ các chân nối của từng Standard Cell.
   - **Dùng ở bước:** Thiết kế vật lý **Place & Route (P&R)** trên Cadence Innovus hoặc OpenROAD.
   - **Liên hệ:** Nhận Gate-Level Netlist đã tổng hợp từ `.lib` và kiểm chứng bằng `.v` để sắp xếp vị trí cell và nối dây thực tế trên chip.

### Các đuôi file hỗ trợ khác
- **`.tcl`** (`adk.tcl`, `pdk_setup.tcl`): Script cấu hình sẵn đường dẫn và tham số công nghệ (driving cell, tie cell, filler cell, routing layers...) dùng cho Genus / Innovus.
- **`.sh`** (`pdk_env.sh`) & **`.f`** (`stdcells.f`): Script nạp biến môi trường và filelist giúp gọi nhanh `stdcells.lib` / `stdcells.v` mà không cần sửa đường dẫn cứng.
- **`.captable`** (`rtk-typical.captable`): Bảng điện dung ký sinh của dây kim loại giúp ước lượng delay chính xác khi tổng hợp và P&R.
- **`.gds`** (`stdcells.gds`) & **`.map`** (`rtk-stream-out.map`): Bản vẽ layout vật lý chi tiết của các cell và bảng ánh xạ layer để xuất file chip cuối cùng (GDSII).
- **`.cdl`** (`stdcells.cdl`): Netlist mức transistor của Standard Cell dùng để đối chiếu LVS (Layout vs. Schematic).
- **`.rule`** (`calibre-drc-block.rule`, `calibre-lvs.rule`) & **`.lyp` / `.layerprops`**: Bộ luật kiểm tra lỗi thiết kế vật lý (DRC/LVS) và cấu hình hiển thị layer trên KLayout / Calibre.

---

## 4. Cách sử dụng nhanh

### Thiết lập đường dẫn tự động (khuyên dùng)
```bash
# Với terminal Linux / WSL (bash/zsh):
source ProcessDesignKit/pdk_env.sh
```
Hoặc trong script TCL của Cadence Genus / Innovus:
```tcl
source "../../ProcessDesignKit/pdk_setup.tcl"
```

### Ví dụ chạy Gate-Level Simulation (GLS) nhanh với `stdcells.v`
*(Luôn truyền `-timescale 1ns/1ps` vì `stdcells.v` không khai báo sẵn timescale; nên chạy zero-delay kiểm tra logic trước rồi mới nạp `.sdf`.)*

- **Cadence Xcelium:**
  ```bash
  source ProcessDesignKit/pdk_env.sh
  xrun -64bit -clean -timescale 1ns/1ps -nospecify -notimingchecks \
      "$PDK_STDCELL_V" path/to/sram_macros/*.v netlist.v tb_gemm_sram.v
  ```
- **ModelSim / QuestaSim:**
  ```bash
  source ProcessDesignKit/pdk_env.sh
  vlib work
  vlog -timescale 1ns/1ps "$PDK_STDCELL_V" path/to/sram_macros/*.v netlist.v tb_gemm_sram.v
  vsim -c -t 1ps +nospecify +notimingchecks tb_gemm_sram -do "run -all; quit"
  ```
- **Icarus Verilog (miễn phí, kết hợp netlist tổng hợp từ Yosys):**
  ```bash
  source ProcessDesignKit/pdk_env.sh
  iverilog -g2005 -o sim_gls "$PDK_STDCELL_V" path/to/sram_macros/*.v netlist.v tb_gemm_sram.v
  vvp sim_gls
  ```
- **Vivado Simulator (`xsim`):**
  ```bash
  source ProcessDesignKit/pdk_env.sh
  xvlog "$PDK_STDCELL_V" path/to/sram_macros/*.v netlist.v tb_gemm_sram.v
  xelab -timescale 1ns/1ps -nospecify -notimingchecks tb_gemm_sram -s gls_sim
  xsim gls_sim -runall
  ```
