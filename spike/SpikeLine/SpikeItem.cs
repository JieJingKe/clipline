namespace Clipline.Spike;

internal enum SpikeKind
{
    Text,
    Image,
}

internal sealed class SpikeItem
{
    public required SpikeKind Kind { get; init; }
    public string? Text { get; init; }
    public string? FilePath { get; init; }
    public required string Label { get; set; }
    public bool IsMonospace { get; init; }

    public string Display => Text ?? string.Empty;

    /// 日志摘要：**只报类型和长度，绝不包含剪贴板正文**。
    ///
    /// 剪贴板里可能有密码、验证码、身份证号，而日志文件不会随进程退出清除，
    /// 把正文写进去等于明文落盘。排查问题时看长度和类型就够定位问题。
    public string Preview => Kind switch
    {
        SpikeKind.Image => "image",
        _ => $"text len={Display.Length}",
    };
}
