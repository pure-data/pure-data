#ifdef MAX
#define A_PDFLOAT 1
#define A_PDSYMBOL 2
#define A_PDSEMI 4
#else
#define A_PDFLOAT A_FLOAT
#define A_PDSYMBOL A_SYMBOL
#define A_PDSEMI A_SEMI
#endif

    /* each stream is used by one thread only, so its lock isn't needed; taking
    it for every byte makes the transfer much slower, especially on macOS */
#ifdef _WIN32
#define PD_TILDE_GETC getc
#define PD_TILDE_PUTC putc
#else
#define PD_TILDE_GETC getc_unlocked
#define PD_TILDE_PUTC putc_unlocked
#endif

static void pd_tilde_putfloat(float f, FILE *fd)
{
    const unsigned char *bytes = (const unsigned char *)&f;
    int i;
    PD_TILDE_PUTC(A_PDFLOAT, fd);
    for (i = 0; i < (int)sizeof(f); i++)
        PD_TILDE_PUTC(bytes[i], fd);
}

static void pd_tilde_putsymbol(t_symbol *s, FILE *fd)
{
    const char *sp = s->s_name;
    PD_TILDE_PUTC(A_PDSYMBOL, fd);
    do
        PD_TILDE_PUTC(*sp, fd);
    while (*sp++);
}

static void pd_tilde_putsemi(FILE *fd)
{
    PD_TILDE_PUTC(A_PDSEMI, fd);
}

static int pd_tilde_getatom(t_atom *ap, FILE *fd)
{
    char buf[MAXPDSTRING];
    while (1)
    {
        int type = PD_TILDE_GETC(fd), fill;
        float f;
        switch (type)
        {
        case EOF:
            return (0);
        case A_PDSEMI:
            SETSEMI(ap);
            return (1);
        case A_PDFLOAT:
            for (fill = 0; fill < (int)sizeof(f); fill++)
            {
                int c = PD_TILDE_GETC(fd);
                if (c == EOF)
                    return (0);
                ((unsigned char *)&f)[fill] = c;
            }
            SETFLOAT(ap, f);
            return (1);
        case A_PDSYMBOL:
            for (fill = 0; fill < MAXPDSTRING; fill++)
            {
                int c = PD_TILDE_GETC(fd);
                if (c == EOF)
                    return (0);
                else buf[fill] = c;
                if (!c)
                {
                    SETSYMBOL(ap, gensym(buf));
                    return (1);
                }
            }
            return (0);
        }
    }
}
