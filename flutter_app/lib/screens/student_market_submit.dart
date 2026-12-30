part of 'student_market_page.dart';

class _Submit extends StatefulWidget {
  final MarketSession market;
  const _Submit(this.market);
  @override
  State<_Submit> createState() => _SubmitState();
}

class _SubmitState extends State<_Submit> {
  final title = TextEditingController(),
      subject = TextEditingController(),
      description = TextEditingController(),
      price = TextEditingController();
  MarketKind kind = MarketKind.summary;
  String grade = 'scientific', cover = 'biology', name = '';
  Uint8List? pdf;
  bool original = false, picking = false, sending = false;
  String? error;
  // Retrying the same upload after a timeout must not create a second listing.
  String? requestId;
  int? get amount => marketPrice(price.text);
  MarketSnapshot get data => widget.market.data!;
  bool get valid =>
      original &&
      pdf != null &&
      amount != null &&
      amount! > data.feeFor(amount!) &&
      title.text.trim().isNotEmpty &&
      subject.text.trim().isNotEmpty &&
      description.text.trim().isNotEmpty;

  @override
  void dispose() {
    for (final c in [title, subject, description, price]) {
      c.dispose();
    }
    super.dispose();
  }

  void _edit(VoidCallback change) => setState(() {
    requestId = null;
    error = null;
    change();
  });

  Future<void> _pick() async {
    if (picking || sending) return;
    setState(() => picking = true);
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );
      if (files.isEmpty || !mounted) return;
      final file = files.first;
      if (!file.name.toLowerCase().endsWith('.pdf') ||
          await file.xFile.length() > maxMarketPdf) {
        throw const MarketIssue('اختار ملف PDF بحجم 5 ميگابايت أو أقل');
      }
      final bytes = await file.xFile.readAsBytes();
      if (!isMarketPdf(bytes)) {
        throw const MarketIssue('اختار ملف PDF سليم بحجم 5 ميگابايت أو أقل');
      }
      if (!mounted) return;
      _edit(() {
        pdf = bytes;
        name = file.name;
        original = false;
        final base = name.substring(0, name.length - 4);
        title.text = base.characters.take(60).toString();
      });
    } catch (e) {
      if (mounted) {
        _tell(
          context,
          e is MarketIssue ? e.message : 'تعذّر فتح الملف، جرّب من جديد',
        );
      }
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  MarketItem get draft => MarketItem(
    id: '',
    sellerId: '',
    author: data.name,
    title: title.text.trim().isEmpty ? 'عنوان الملف' : title.text.trim(),
    subject: subject.text.trim().isEmpty ? kind.label : subject.text.trim(),
    grade: grade,
    kind: kind,
    cover: cover,
    description: description.text.trim(),
    price: amount ?? 0,
    pages: 0,
    mine: true,
    status: MarketStatus.pending,
  );

  Future<void> _submit() async {
    if (!valid || sending || picking) return;
    setState(() {
      sending = true;
      error = null;
    });
    final random = math.Random.secure();
    requestId ??= List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    try {
      await widget.market.submit(draft, pdf!, requestId!, original: original);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = _message(e);
          sending = false;
        });
      }
    }
  }

  Widget _label(String s) => Padding(
    padding: const EdgeInsets.only(top: 19, bottom: 9),
    child: _text(s, 17.5),
  );

  Widget _entry(
    TextEditingController c,
    String hint,
    int max, {
    int lines = 1,
  }) => TextField(
    controller: c,
    style: _style(16),
    maxLength: max,
    minLines: lines,
    maxLines: lines,
    onChanged: (_) => _edit(() {}),
    decoration: _field(hint).copyWith(counterText: ''),
  );

  @override
  Widget build(BuildContext context) {
    final fee = data.feeFor(amount ?? 0);
    return PopScope(
      canPop: !sending,
      child: Scaffold(
        backgroundColor: _bg,
        body: _limit(
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                _header(context, 'إضافة ملف'),
                Expanded(
                  child: AbsorbPointer(
                    absorbing: sending || picking,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
                      children: [
                        _tap(
                          _pick,
                          Container(
                            padding: const EdgeInsets.all(13),
                            decoration: _dec(shadow: true),
                            child: Row(
                              children: [
                                Container(
                                  width: 81,
                                  height: 98,
                                  alignment: Alignment.center,
                                  decoration: _dec(
                                    color: _tints[cover]!,
                                    r: 14,
                                  ),
                                  child: pdf == null
                                      ? _art(AkArt.attachment, 41)
                                      : _Book(draft, 60),
                                ),
                                const SizedBox(width: 13),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _text(
                                        pdf == null ? 'اختار ملف PDF' : name,
                                        17,
                                        lines: 2,
                                      ),
                                      const SizedBox(height: 6),
                                      _text(
                                        pdf == null
                                            ? 'لحد 5 ميگابايت'
                                            : '${(pdf!.length / 1048576).toStringAsFixed(2)} ميگابايت',
                                        14,
                                        color: _dim,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (picking)
                                  const CircularProgressIndicator()
                                else
                                  _art(
                                    pdf == null ? AkArt.add : AkArt.edit,
                                    25,
                                  ),
                              ],
                            ),
                          ),
                        ),
                        _label('عنوان الملف'),
                        _entry(title, 'مثلاً ملخّص الوراثة', 60),
                        _label('نوع الملف'),
                        _choices(
                          MarketKind.values.map((k) => k.label).toList(),
                          kind.index,
                          (i) => _edit(() => kind = MarketKind.values[i]),
                        ),
                        _label('المادة والمرحلة'),
                        _entry(subject, 'المادة أو الموضوع', 28),
                        const SizedBox(height: 9),
                        _gradeSelect(grade, (s) => _edit(() => grade = s!)),
                        _label('غلاف الملف'),
                        Row(
                          children: [
                            for (final (i, key) in marketCovers.indexed)
                              Expanded(
                                child: _tap(
                                  () => _edit(() => cover = key),
                                  Container(
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 3,
                                    ),
                                    padding: const EdgeInsets.all(4),
                                    decoration: _dec(
                                      color: cover == key
                                          ? _mint
                                          : Colors.white,
                                      r: 12,
                                      border: cover == key ? _green : _border,
                                    ),
                                    child: Stack(
                                      children: [
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            9,
                                          ),
                                          child: Image.asset(
                                            'assets/images/market_$key.webp',
                                            fit: BoxFit.cover,
                                          ),
                                        ),
                                        if (cover == key)
                                          Positioned(
                                            right: 0,
                                            bottom: 0,
                                            child: CircleAvatar(
                                              radius: 11,
                                              backgroundColor: _green,
                                              child: const Icon(
                                                Icons.check,
                                                color: Colors.white,
                                                size: 15,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  label: [
                                    'غلاف الأحياء',
                                    'غلاف الفيزياء',
                                    'غلاف الكيمياء',
                                    'غلاف التخطيط',
                                  ][i],
                                ),
                              ),
                          ],
                        ),
                        _label('وصف الملف'),
                        _entry(
                          description,
                          'شنو راح يلكه الطالب بالملف؟',
                          400,
                          lines: 3,
                        ),
                        _label('سعر الملف'),
                        TextField(
                          controller: price,
                          style: _style(20),
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp('[0-9٠-٩۰-۹]'),
                            ),
                          ],
                          onChanged: (_) => _edit(() {}),
                          maxLength: 6,
                          decoration: _field('السعر بالنقاط').copyWith(
                            counterText: '',
                            prefixIcon: Center(
                              widthFactor: 1,
                              child: _coin(25),
                            ),
                            suffixText: 'نقطة',
                            errorText:
                                price.text.isNotEmpty &&
                                    (amount == null || amount! <= fee)
                                ? 'اكتب سعر يخلّيلك نقاط بعد العمولة'
                                : null,
                          ),
                        ),
                        const SizedBox(height: 13),
                        Container(
                          decoration: _dec(color: _mint),
                          padding: const EdgeInsets.all(15),
                          child: Column(
                            children: [
                              _amount(
                                'عمولة أكادمي (${data.feePercent}%)',
                                fee,
                              ),
                              const Divider(
                                height: 25,
                                color: Color(0xffbddccb),
                              ),
                              _amount(
                                'يوصلك من كل بيعة',
                                (amount ?? 0) - fee,
                                net: true,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        CheckboxListTile(
                          value: original,
                          contentPadding: EdgeInsets.zero,
                          activeColor: _green,
                          controlAffinity: ListTileControlAffinity.leading,
                          title: _text('هذا شغلي الأصلي وعندي حق بيعه', 16),
                          onChanged: (v) => _edit(() => original = v == true),
                        ),
                        if (error != null)
                          _text(error!, 16, center: true, color: _brown),
                      ],
                    ),
                  ),
                ),
                _bottom(
                  _button(
                    'إرسال للمراجعة',
                    valid && !picking && !sending ? _submit : null,
                    loading: sending,
                    icon: Icons.verified_user_outlined,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
